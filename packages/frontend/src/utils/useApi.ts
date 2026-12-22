/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import {
	Inputs, useEffect, useMemo, useState,
} from "preact/hooks";
import { backendBaseUrl } from "../config";
import { TAuthInfo } from "../auth/types";
import { externalDisconnect } from "../auth/context.tsx";

interface UseApiOptions {
	method?: string,
	body?: any,
	if?: boolean,
	retryIfUnauthorized?: boolean
}

interface APIResponse<T> {
	status: number,
	message?: string,
	data?: T
}

interface ApiOptions {
	method?: string,
	body?: any,
	headers?: Record<string, string>,
	signal?: AbortSignal,
	if?: boolean,
	retryIfUnauthorized?: boolean,
}

interface ApiRawOptions {
	method?: string,
	body?: BodyInit,
	headers?: Record<string, string>,
	signal?: AbortSignal,
	if?: boolean,
	retryIfUnauthorized?: boolean,
}

export function useApi<T>(
	url: string,
	deps?: Inputs,
	options?: UseApiOptions,
) {
	const [result, setResult] = useState<{
		url: string,
		value: APIResponse<T>
	}>();
	const pending = useMemo<APIResponse<T>>(() => ({ status: 0 }), []);

	const stringDeps = JSON.stringify(deps);

	const optionsString = JSON.stringify(options);
	const opt: UseApiOptions | undefined = useMemo(
		() => optionsString !== undefined ? JSON.parse(optionsString) : undefined,
		[optionsString],
	);

	useEffect(() => {
		const controller = new AbortController();
		setResult(previous => previous && (previous.value.status < 0 || previous.value.status >= 400) ? undefined : previous);
		const signal = (options?.method ?? "GET") === "GET" ? controller.signal : undefined;
		api<T>(url, {
			...options,
			signal,
		}).then((value) => {
			if (!controller.signal.aborted) {
				setResult({
					url,
					value,
				});
			}
		});
		return () => controller.abort();
	}, [
		url,
		opt,
		stringDeps,
	]);

	return result?.url === url && options?.if !== false ? result.value : pending;
}

export async function api<T>(url: string, options?: ApiOptions): Promise<APIResponse<T>> {
	return apiRaw<T>(url, "application/json", {
		method: options?.method,
		body: JSON.stringify(options?.body),
		headers: options?.headers,
		signal: options?.signal,
		if: options?.if,
		retryIfUnauthorized: options?.retryIfUnauthorized,
	});
}

// A burst of 401 responses shares one renewal. Never replay a request
// under another account or start a second renewal on the retry.
let renewal: {
	token: string,
	result: Promise<string | null>
} | undefined;

async function renew(token: string) {
	const refreshToken = localStorage.getItem("refreshToken");
	const deviceId = localStorage.getItem("deviceId");
	if (!refreshToken || !deviceId) { return null; }
	const res = await api<TAuthInfo>("/auth/refresh", {
		method: "PATCH",
		body: {
			device: deviceId,
			token: refreshToken,
		},
		retryIfUnauthorized: false,
	});
	if (localStorage.getItem("token") !== token || localStorage.getItem("refreshToken") !== refreshToken) {
		return null;
	}
	if (res.status === 200 && res.data) {
		localStorage.setItem("refreshToken", res.data.refresh_token);
		localStorage.setItem("deviceId", res.data.deviceId);
		localStorage.setItem("token", res.data.token);
		return res.data.token;
	}
	if (res.status === 403 || res.status === 401) { externalDisconnect(); }
	return null;
}

export async function apiRaw<T>(url: string, type?: string, options?: ApiRawOptions): Promise<APIResponse<T>> {
	let response: Response;
	let responseText: string;
	const token = localStorage.getItem("token");
	if (options?.if !== false) {
		try {
			response = await apiResponseRaw(url, type, options);
			responseText = await response.text();
		} catch {
			return {
				status: -1,
				message: "Connexion interrompue. Réessayez dans un instant.",
			};
		}
	} else {
		return { status: 0 };
	}
	if (!response.ok) {
		if (response.status === 401 && token && options?.retryIfUnauthorized !== false && !options?.signal?.aborted) {
			if (token === localStorage.getItem("token") && renewal?.token !== token) {
				const result = renew(token);
				renewal = {
					token,
					result,
				};
				result.then((next) => {
					if (!next && renewal?.result === result) { renewal = undefined; }
				});
			}
			const next = renewal?.token === token ? await renewal.result : null;
			if (next && localStorage.getItem("token") === next && !options?.signal?.aborted) {
				return apiRaw<T>(url, type, {
					...options,
					retryIfUnauthorized: false,
				});
			}
		}

		if (responseText.length != 0) {
			return {
				status: response.status,
				message: responseText,
			};
		} else {
			return {
				status: response.status,
				message: "Erreur inconnue",
			};
		}
	}
	if (response.status === 204) {
		return { status: response.status };
	}

	try {
		return {
			status: response.status,
			data: JSON.parse(responseText, (key, value) => {
				// Free-form identity text can itself be a calendar date.
				if (key === "tagline" || key === "about" || key === "name") { return value; }
				if (typeof value === "string") {
					if (isISODateTime(value)) {
						return new Date(value);
					} else if (isISODate(value)) {
						return new Date(value);
					}
				}
				return value;
			}),
		};
	} catch {
		return {
			status: response.status,
			message: responseText,
		};
	}
}

export async function apiResponseRaw(url: string, type?: string, options?: ApiRawOptions): Promise<Response> {
	const headers = new Headers(options?.headers);
	const token = localStorage.getItem("token") ?? "";
	headers.append("Authorization", `Bearer ${token}`);
	if (type !== undefined) {
		headers.append("Content-Type", type);
	}
	const init: RequestInit = {
		method: options?.method ?? "GET",
		mode: "cors",
		body: options?.body,
		headers: headers,
		signal: options?.signal,
		credentials: "same-origin",
	};
	return await fetch(backendBaseUrl + url, init);
}

export function isISODateTime(date: string): boolean {
	const regex =
		/^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}(\.[0-9]{1,6})?(Z|[+-][0-9]{2}:[0-9]{2})$/i;
	return regex.test(date);
}

export function isISODate(date: string): boolean {
	const regex = /^[0-9]{4}-[0-9]{2}-[0-9]{2}$/i;
	return regex.test(date);
}

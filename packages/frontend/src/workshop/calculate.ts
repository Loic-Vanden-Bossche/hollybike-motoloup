import {
	useEffect, useRef, useState,
} from "preact/hooks";
import { problem } from "../club/shared";
import { api } from "../utils/useApi";

// Parameter changes invalidate the previous request, including late replies.
export function useCalculation<T>(url: string, version: string) {
	const [data, save] = useState<T>();
	const [busy, wait] = useState(false);
	const [error, fail] = useState("");
	const task = useRef<AbortController | null>(null);
	useEffect(() => {
		save(undefined);
		fail("");
		wait(false);
		return () => task.current?.abort();
	}, [url, version]);
	async function calculate(body: object) {
		task.current?.abort();
		const read = new AbortController();
		task.current = read;
		wait(true);
		save(undefined);
		fail("");
		const result = await api<T>(url, {
			method: "POST",
			body,
			parseDates: false,
			signal: read.signal,
		});
		if (read.signal.aborted) { return; }
		wait(false);
		if (!result.data) {
			fail([400, 422].includes(result.status) && result.message && result.message.length < 240 ?
				result.message :
				result.status === 503 && url.endsWith("/loops") ?
					"Le moteur de calcul est indisponible pour cette pratique. Vos réglages sont conservés." :
					problem(result.status));
			return;
		}
		save(result.data);
		return result.data;
	}
	return {
		busy,
		data,
		error,
		calculate,
	};
}

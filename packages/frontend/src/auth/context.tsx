/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import {
	ComponentChildren, createContext,
} from "preact";
import type {
	TAuthInfo, TLogin,
} from "./types";
import {
	useCallback, useContext,
	useEffect, useRef, useState,
} from "preact/hooks";
import { api } from "../utils/useApi.ts";
import { useUser } from "../user/useUser.tsx";
import { toast } from "react-toastify";

type AuthContext = {
	token?: string;
	isLoggedIn: boolean;
	loading: boolean;
	login: (data: TLogin) => void;
	accept: (session: TAuthInfo) => Promise<number | undefined>;
	disconnect: () => void
};

const Auth = createContext<AuthContext>({
	token: undefined,
	isLoggedIn: false,
	loading: true,
	login: _data => void 0,
	accept: async () => undefined,
	disconnect: () => {},
});

export let externalDisconnect = () => {};

export function useAuth() {
	return useContext(Auth);
}

type Props = { children: ComponentChildren };

export const AuthContextProvider = ({ children }: Props) => {
	const [loading, setLoading] = useState(true);
	const submitting = useRef(false);

	const [token, setToken] = useState<string>();

	const user = useUser();

	useEffect(() => {
		const token = localStorage.getItem("token");
		if (token != null) {
			setToken(token);
			user.fetchUser().then(() => {
				setLoading(false);
			});
		} else {
			setLoading(false);
		}
	}, []);

	const accept = async (session: TAuthInfo) => {
		localStorage.setItem("token", session.token);
		localStorage.setItem("refreshToken", session.refresh_token);
		localStorage.setItem("deviceId", session.deviceId);
		const profile = await user.fetchUser();
		if (!profile) { user.clean(); }
		setToken(localStorage.getItem("token") ?? undefined);
		return profile?.association.id;
	};

	const login = async (data: TLogin) => {
		if (submitting.current || loading) { return; }
		submitting.current = true;
		setLoading(true);
		try {
			const res = await api<TAuthInfo>("/auth/login", {
				method: "POST",
				body: data,
				retryIfUnauthorized: false,
			});
			if (res.status === 200 && res.data) {
				await accept(res.data);
			} else if (res.status === 404 || res.status === 401) {
				toast.warning("Adresse e-mail ou mot de passe incorrect.");
			} else {
				toast.error("Connexion impossible. Vérifiez votre réseau et réessayez.");
			}
		} finally {
			submitting.current = false;
			setLoading(false);
		}
	};

	const disconnect = useCallback(() => {
		localStorage.removeItem("token");
		localStorage.removeItem("refreshToken");
		localStorage.removeItem("deviceId");
		setToken(undefined);
		user.clean();
		// Expired sessions must not interrupt a public help article.
		if (!/^\/(?:guide|difficulty|invite|discovery)(?:\/|$)/.test(window.location.pathname)) { document.location.assign("/login"); }
	}, []);

	externalDisconnect = disconnect;

	return (
		<Auth.Provider
			value={{
				token,
				isLoggedIn: !!token,
				loading: loading,
				login,
				accept,
				disconnect,
			}}
		>
			{ children }
		</Auth.Provider>
	);
};

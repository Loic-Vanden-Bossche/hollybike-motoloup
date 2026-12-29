import { useLocation } from "react-router-dom";
import {
	useEffect, useState,
} from "preact/hooks";
import { Card } from "../components/Card/Card";
import {
	Brand, Contours,
} from "../theme/Brand";
import { api } from "../utils/useApi";
import { Feedback } from "../club/shared";
import { Arrival } from "./Arrival";
import type { AlertInfo } from "./model";

export default function Friend() {
	const { hash } = useLocation();
	return <PrivatePage key={hash} token={hash.slice(1)} />;
}
function PrivatePage({ token }: { token: string }) {
	const [state, set] = useState<{
		status: number;
		data?: AlertInfo
	}>({ status: 0 });
	const [tick, retry] = useState(0);
	const valid = /^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/i.test(token);
	useEffect(() => {
		if (!valid) { return; }
		let pending: AbortController | undefined;
		let timer = 0,
			expiry = 0;
		function clear() {
			pending?.abort();
			window.clearTimeout(timer);
			window.clearTimeout(expiry);
		}
		function unavailable() {
			clear();
			set({ status: 404 });
		}
		async function load(reset = false) {
			pending?.abort();
			window.clearTimeout(timer);
			if (reset || document.hidden) {
				clear();
				set({ status: 0 });
				if (document.hidden) { return; }
			}
			const check = new AbortController();
			pending = check;
			const {
				status, data,
			} = await api<AlertInfo>("/voyage/family", {
				body: { token },
				method: "POST",
				anonymous: true,
				parseDates: false,
				signal: check.signal,
			});
			if (check.signal.aborted) { return; }
			window.clearTimeout(expiry);
			if (!data) {
				set({ status });
				return;
			}
			const left = data.expires - Date.now();
			if (!(left > 0)) { return unavailable(); }
			set({
				status,
				data,
			});
			if (left <= 2147483647) { expiry = window.setTimeout(unavailable, left); }
			timer = window.setTimeout(() => load(), 30000);
		}
		const refresh = () => load(true);
		const hide = () => {
			clear();
			set({ status: 0 });
		};
		document.addEventListener("visibilitychange", refresh);
		window.addEventListener("pagehide", hide);
		window.addEventListener("pageshow", refresh);
		void refresh();
		return () => {
			clear();
			document.removeEventListener("visibilitychange", refresh);
			window.removeEventListener("pagehide", hide);
			window.removeEventListener("pageshow", refresh);
		};
	}, [
		token,
		tick,
		valid,
	]);
	return (
		<main className="hb-stack relative max-w-xl p-4 sm:py-12 mx-auto">
			<Contours />
			<Brand />
			<Card className="hb-stack">
				<h1 className="text-xl font-bold">Nouvelles du voyage</h1>
				{ !valid || [
					400,
					403,
					404,
					410,
				].includes(state.status) ?
					<p role="status">Ce lien est incomplet, expiré ou révoqué.</p> :
					state.data && state.data.expires > Date.now() ?
						<Arrival info={state.data} now={Date.now()} /> :
						<Feedback status={state.status} retry={() => retry(t => t + 1)} /> }
			</Card>
		</main>
	);
}

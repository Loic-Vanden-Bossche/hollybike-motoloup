import {
	useEffect, useRef, useState,
} from "preact/hooks";
import { toast } from "react-toastify";
import { api } from "../../utils/useApi";
import { problem } from "../../club/shared";
import type {
	Command, Coordination,
} from "./model";

// Keep the same refresh cadence as the group board. A patch always refers to
// the version on screen when the choice / confirmation was made.
export function useCoordination(event: number, active: boolean, tick: number | undefined, refresh: () => void, canWrite = true) {
	const url = `/events/${event}/group/coordination`;
	const [coord, update] = useState<Coordination>();
	const [status, report] = useState(0);
	const [busy, setBusy] = useState(false);
	const pending = useRef(false);
	const controller = useRef<AbortController | null>(null);
	const current = useRef(false);
	// A confirmation can outlive the stop declaration, e.g. after changing tabs.
	const writeAllowed = useRef(canWrite);
	writeAllowed.current = canWrite;
	useEffect(() => {
		current.current = active;
		if (!active) {
			setBusy(false);
			update(undefined);
			report(0);
		}
		return () => { current.current = false; };
	}, [active, event]);
	function accept(result: {
		status: number;
		data?: Coordination;
	}) {
		if (!current.current) { return; }
		if (result.data) {
			update(result.data);
		} else if (result.status === 401 || result.status === 403 || result.status === 404) {
			update(undefined);
		}
		report(result.status);
	}
	useEffect(() => {
		if (!active || pending.current || tick == null) { return; }
		const read = new AbortController();
		controller.current = read;
		api<Coordination>(url, {
			parseDates: false,
			signal: read.signal,
		}).then((result) => { if (!read.signal.aborted) { accept(result); } });
		return () => read.abort();
	}, [
		url,
		tick,
		active,
	]);
	async function send(command: Command) {
		if (!current.current || !coord || status !== 200 || pending.current || document.hidden) { return false; }
		if (!writeAllowed.current) {
			toast.error("À l’arrêt, vérifiez l’état du groupe avant de confirmer.");
			return false;
		}
		pending.current = true;
		setBusy(true);
		controller.current?.abort();
		try {
			const result = await api<Coordination>(url, {
				method: "PATCH",
				parseDates: false,
				body: {
					...command,
					version: coord.version,
				},
			});
			if (!current.current) { return false; }
			if (result.status === 200 && result.data) {
				accept(result);
				toast.success("Groupe mis à jour");
				return true;
			}
			if (result.status !== 400) { accept(result); }
			toast.error(result.status === 409 ?
				"Le groupe a changé. Vérifiez le départ actuel et les accords reçus avant de reprendre." :
				problem(result.status));
			return false;
		} finally {
			pending.current = false;
			if (current.current) {
				setBusy(false);
				refresh();
			}
		}
	}
	return {
		coord,
		busy,
		status,
		send,
	};
}

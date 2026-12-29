import {
	useState, useRef, useEffect, useCallback,
} from "preact/hooks";
import { toast } from "react-toastify";
import { api } from "../utils/useApi";
import { problem } from "../club/shared";
import { useUser } from "../user/useUser";

// Panel mutations return the current view for this account. Never let a
// delayed refresh overwrite a newer response or leak a previous club’s data.
export function usePanel<T>(path: string, enabled = true) {
	const { user } = useUser();
	const scope = `${user?.id}:${path}`;
	const [result, set] = useState<{
		scope: string;
		status: number;
		data?: T
	}>();
	const [busy, wait] = useState(false);
	const request = useRef<AbortController | null>(null);
	const writing = useRef(false);
	const refresh = useCallback(async () => {
		if (!enabled || writing.current) {
			return;
		}
		request.current?.abort();
		const read = new AbortController();
		request.current = read;
		const response = await api<T>(path, {
			signal: read.signal,
			parseDates: false,
		});
		if (!read.signal.aborted) {
			set({
				...response,
				scope,
			});
		}
	}, [
		scope,
		path,
		enabled,
	]);
	useEffect(() => {
		writing.current = false;
		wait(false);
		void refresh();
		return () => request.current?.abort();
	}, [refresh]);

	async function send(body: object, failure?: (status: number) => boolean) {
		if (!enabled || writing.current) {
			return;
		}
		request.current?.abort();
		const write = new AbortController();
		request.current = write;
		writing.current = true;
		wait(true);
		const response = await api<T>(path, {
			body,
			method: "POST",
			parseDates: false,
			signal: write.signal,
		});
		if (write.signal.aborted) {
			return;
		}
		writing.current = false;
		wait(false);
		if (response.data) {
			set({
				...response,
				scope,
			});
			return response.data;
		}
		if (!failure?.(response.status)) {
			toast.error([400, 409].includes(response.status) && response.message && response.message.length < 240 ?
				response.message :
				problem(response.status));
		}
		if (response.status === 409) {
			void refresh();
		}
		if ([
			403,
			404,
			410,
		].includes(response.status)) {
			set({
				scope,
				status: response.status,
			});
		}
	}
	const current = result?.scope === scope && enabled ? result : undefined;
	return {
		busy,
		send,
		refresh,
		status: current?.status ?? 0,
		data: current?.data,
	};
}

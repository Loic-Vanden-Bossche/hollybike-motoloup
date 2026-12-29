import {
	useEffect, useState,
} from "preact/hooks";
import { api } from "../utils/useApi";
import type { RecordLine } from "./riderProgress";

interface PersonalPage {
	owner: number;
	rides: (Omit<RecordLine, "id"> & {
		id: string;
		name: string;
		revision: number
	})[];
	more: boolean;
}

// Only summary data is needed here. Keep 64-bit ride ids intact for pagination and corrections.
export function usePersonalRecords(owner: number | undefined, revision: number) {
	const [result, receive] = useState<{
		owner: number;
		status: number;
		records: RecordLine[]
	}>();
	useEffect(() => {
		if (!owner) { return; }
		const controller = new AbortController();
		const { signal } = controller;
		async function read(user: number) {
			const records: RecordLine[] = [];
			let after = "0";
			while (!signal.aborted) {
				const {
					data, status,
				} = await api<PersonalPage>(`/rider/personal?summary=1&after=${after}`, {
					signal,
					parseDates: false,
				});
				if (signal.aborted) { return; }
				if (data?.owner !== user || !Array.isArray(data.rides) || data.more && !data.rides.length) {
					receive({
						owner: user,
						status: data ? -1 : status,
						records: [],
					});
					return;
				}
				for (const {
					id, name, ...ride
				} of data.rides) {
					if (!/^[1-9]\d{0,18}$/.test(id) || id.length < after.length || id.length === after.length && id <= after) {
						receive({
							owner: user,
							status: -1,
							records: [],
						});
						return;
					}
					after = id;
					records.push({
						...ride,
						id: -1 - records.length,
						personalId: id,
						title: name,
					});
				}
				if (!data.more) {
					receive({
						owner: user,
						status,
						records,
					});
					return;
				}
			}
		}
		void read(owner);
		return () => controller.abort();
	}, [owner, revision]);
	return result && result.owner === owner ? result : {
		status: 0,
		records: [],
	};
}

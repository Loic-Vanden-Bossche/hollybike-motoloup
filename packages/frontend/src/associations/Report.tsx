/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import { useState } from "preact/hooks";
import { toast } from "react-toastify";
import { Card } from "../components/Card/Card.tsx";
import { Button } from "../components/Button/Button.tsx";
import { apiResponseRaw } from "../utils/useApi.ts";
import { TAssociation } from "../types/TAssociation.ts";
import { localMinute } from "../events/eventValues.ts";
import {
	download, problem,
} from "../club/shared.tsx";

export function Report({ association }: { association: TAssociation }) {
	const [start, setStart] = useState(() => {
		const previous = new Date();
		previous.setFullYear(previous.getFullYear() - 1);
		return localMinute(previous).slice(0, 10);
	});
	const [end, setEnd] = useState(() => localMinute(new Date()).slice(0, 10));
	const [year, setYear] = useState(() => String(new Date().getFullYear()));
	const [busy, setBusy] = useState<"period" | "year">();
	const reversed = !!start && !!end && start > end;
	const validDates = start.length === 10 && end.length === 10 && !reversed;
	const validYear = /^\d{4}$/.test(year) && Number(year) >= 1000 && Number(year) < 9999;

	async function exportReport(range: "period" | "year") {
		if (busy) { return; }
		let path = `/associations/${association.id}/expenses`;
		if (range === "year") {
			path += `/year/${year}`;
		} else {
			// The API excludes the upper bound. Include the whole last local day, even across a DST change.
			const nextDay = new Date(`${end}T00:00`);
			nextDay.setDate(nextDay.getDate() + 1);
			const query = new URLSearchParams({
				start: new Date(`${start}T00:00`).toISOString(),
				end: nextDay.toISOString(),
			});
			path += `?${query}`;
		}
		setBusy(range);
		try {
			const response = await apiResponseRaw(path);
			if (!response.ok || !response.headers.get("Content-Type")?.startsWith("text/csv")) {
				toast.error(problem(response.status));
				return;
			}
			const dates = range === "year" ? year : `${start}_${end}`;
			download(await response.blob(), `depenses_${association.id}_${dates}.csv`);
		} catch {
			toast.error("Impossible de télécharger le rapport. Réessayez dans un instant.");
		} finally {
			setBusy(undefined);
		}
	}

	return (
		<>
			<Card className="grid grid-cols-1 sm:grid-cols-2 gap-4 items-center">
				<h2 className="sm:col-span-2 text-xl font-bold tracking-tight">Rapport CSV sur la période</h2>
				<label className="text-sm font-medium text-subtext-1" htmlFor="report-start">Début</label>
				<input
					id="report-start" type="date" max="9999-12-31" className="ui-control px-3 py-2.5 min-w-0 w-full"
					value={start} onInput={e => setStart(e.currentTarget.value)}
				/>
				<label className="text-sm font-medium text-subtext-1" htmlFor="report-end">Fin incluse</label>
				<input
					id="report-end" type="date" max="9999-12-31" className="ui-control px-3 py-2.5 min-w-0 w-full"
					value={end} onInput={e => setEnd(e.currentTarget.value)}
				/>
				{ reversed && <p role="alert" className="sm:col-span-2 text-red">La fin doit être égale ou postérieure au début.</p> }
				<Button
					className="sm:col-span-2 justify-self-center w-full sm:w-auto"
					loading={busy === "period"} disabled={!!busy || !validDates}
					onClick={() => exportReport("period")}
				>Télécharger la période
				</Button>
			</Card>
			<Card className="grid grid-cols-1 sm:grid-cols-2 gap-4 items-center">
				<h2 className="text-xl font-bold tracking-tight sm:col-span-2">Rapport CSV de l’année</h2>
				<label className="text-sm font-medium text-subtext-1" htmlFor="report-year">Année</label>
				<input
					id="report-year" type="number" min="1000" max="9998" className="ui-control px-3 py-2.5 min-w-0 w-full"
					value={year} onInput={e => setYear(e.currentTarget.value)}
				/>
				<Button
					className="sm:col-span-2 justify-self-center w-full sm:w-auto"
					loading={busy === "year"} disabled={!!busy || !validYear}
					onClick={() => exportReport("year")}
				>Télécharger l’année
				</Button>
			</Card>
		</>
	);
}

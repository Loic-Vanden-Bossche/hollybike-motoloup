import {
	useEffect, useState,
} from "preact/hooks";
import {
	activityOf, speeds, estimatedTime,
} from "../club/activities";
import { Clock3 } from "lucide-preact";
import { TEventDetail } from "../types/TEventDetail.ts";

type Step = TEventDetail["journey_steps"][number];
interface Stop {
	name: string,
	pause: number
}
interface Leg {
	end: number,
	seconds: number
}
interface Stage {
	step: Step,
	stops: Stop[],
	seconds: number[],
	estimated: boolean
}

export function readStage(step: Step, source?: unknown): Stage {
	const fallback: Stage = {
		step,
		stops: [],
		estimated: true,
		seconds: [estimatedTime(step.journey.totalDistance, step.activity, step.difficulty?.seconds)],
	};
	const file = source as {
		properties?: {
			roadbook?: {
				version: number,
				doc: {
					stops: Stop[];
					activity?: string
				},
				sections: Leg[]
			}
		},
		geometry?: { coordinates: unknown[] }
	};
	const book = file?.properties?.roadbook;
	const stops = book?.doc?.stops;
	const legs = book?.sections;
	if (book?.version !== 1 || activityOf(book.doc?.activity) !== activityOf(step.activity) || !Array.isArray(stops) || !Array.isArray(legs) ||
		stops.length < 2 || stops.length > 24 || legs.length !== stops.length - 1 ||
		stops.some(s => typeof s?.name !== "string" || s.name.length > 80 || !Number.isInteger(s.pause) || s.pause < 0 || s.pause > 360) ||
		legs.some((l, i) => !Number.isInteger(l?.end) || l.end <= (i ? legs[i - 1].end : 0) || !(l.seconds > 0 && l.seconds <= 86400) || !Number.isFinite(l.seconds)) ||
		legs[legs.length - 1].end + 1 !== file.geometry?.coordinates?.length) { return fallback; }
	return {
		step,
		stops: stops.map((s, i) => ({
			name: s.name,
			pause: step.pauses?.length === stops.length ? step.pauses[i] : s.pause,
		})),
		seconds: legs.map(l => l.seconds),
		estimated: false,
	};
}

export function useStages(steps: Step[]) {
	const [loaded, setLoaded] = useState<{
		steps: Step[],
		stages: Stage[]
	}>();
	useEffect(() => {
		const controller = new AbortController();
		const timeout = setTimeout(() => controller.abort(), 12000);
		let active = true;
		async function load() {
			const stages: Stage[] = [];
			for (const step of [...steps].sort((a, b) => a.position - b.position)) {
				if (!active) { return; }
				let data: unknown;
				try {
					if (step.journey.file && !controller.signal.aborted) {
						const url = new URL(step.journey.file, location.href);
						if (url.protocol === "https:" || url.origin === location.origin) {
							const response = await fetch(url, {
								signal: controller.signal,
								credentials: "omit",
								referrerPolicy: "no-referrer",
							});
							if (response.ok && Number(response.headers.get("content-length")) <= 16000000) {
								data = await response.json();
							}
						}
					}
				} catch { /* Geometry and imported GPX can be unavailable independently. */ }
				stages.push(readStage(step, data));
			}
			clearTimeout(timeout);
			if (active) {
				setLoaded({
					steps,
					stages,
				});
			}
		}
		void load();
		return () => { active = false; clearTimeout(timeout); controller.abort(); };
	}, [steps]);
	return loaded?.steps === steps ? loaded.stages : undefined;
}

export type Pauses = Record<number, number[]>;
export function schedule(stages: Stage[], start: Date, pauses: Pauses) {
	let cursor: number | undefined = start.getTime();
	return stages.map(({
		step, stops, seconds, estimated,
	}) => {
		const begin = cursor;
		let elapsed = 0;
		const rows = stops.map((s, i) => {
			const pause = pauses[step.id]?.[i] ?? s.pause;
			const at = begin === undefined ? undefined : new Date(begin + Math.round(elapsed) * 1000);
			elapsed += (Number.isFinite(pause) ? pause : 0) * 60 + (seconds[i] ?? 0);
			return {
				name: s.name,
				at,
				pause,
			};
		});
		const duration = estimated ? seconds[0] : Math.round(elapsed);
		cursor = begin !== undefined && duration ? begin + duration * 1000 : undefined;
		return {
			rows,
			step,
			estimated,
			end: cursor === undefined ? undefined : new Date(cursor),
		};
	});
}

interface Props {
	rows: ReturnType<typeof schedule>,
	change?: (id: number, values: number[]) => void
}

export function EventSchedule({
	rows, change,
}: Props) {
	const time = (date: Date) => date.toLocaleString("fr-FR", {
		day: "numeric",
		month: "short",
		hour: "2-digit",
		minute: "2-digit",
	});
	return (
		<div className={"grid gap-3 min-w-0"}>
			{ rows.map(({
				step, rows: stops, estimated, end,
			}) =>
				<section key={step.id} className={"rounded-2xl p-3 bg-surface-1 min-w-0 grid gap-2"}>
					<h4 className={"font-semibold break-words"}>{ step.position } · { step.name || step.journey.name }</h4>
					{ stops.map(({
						name, at, pause,
					}, i) =>
						<div key={i} className={"flex items-center flex-wrap gap-2 text-sm"}>
							{ at && <time className={"text-teal tabular-nums"}>{ time(at) }</time> }
							<span className={"flex-1 min-w-20 break-words"}>{ name }</span>
							{ change ?
								<label className={"flex gap-1 items-center"}>
									<input
										type={"number"} aria-label={`Pause à ${name} en minutes`} min={0} max={360} step={1}
										className={"ui-control w-20 p-2"} value={Number.isFinite(pause) ? pause : ""}
										onInput={e => change(step.id, stops.map((s, j) => i === j ? e.currentTarget.valueAsNumber : s.pause))}
									/>
									min
								</label> :
								pause > 0 && <span>Pause { pause } min</span> }
						</div>) }
					<p className={"flex flex-wrap gap-2 items-center text-sm text-subtext-1"}>
						<Clock3 size={15}/>{ end ? `Fin à ${time(end)}` : "Horaire à préciser" }
						{ estimated && (end ? step.difficulty?.seconds ? " · durée du club" : ` · estimation à ${speeds[activityOf(step.activity)]} km/h` : " · tracé indisponible") }
					</p>
				</section>) }
		</div>
	);
}

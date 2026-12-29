import type { Branch } from "./model";
import type { Activity } from "../../club/activities";

export type Point = number[];
interface Leg {
	meters: number;
	seconds: number;
	shape: Point[];
	cycle?: object | null;
}
interface Route {
	start: Point;
	end: Point;
	profile: "fast";
	activity: Activity;
	avoidHighways: boolean;
	avoidTolls: boolean;
	variant?: "direct";
}
export type Cost = {
	seconds: number;
	meters: number;
} | { error: string };
export type Candidate = {
	name: string;
	step: number;
	costs: Map<number, Cost>;
};

export function gap(a: Point, b: Point) {
	return 111195 * Math.hypot((a[0] - b[0]) * Math.cos((a[1] + b[1]) * Math.PI / 360), a[1] - b[1]);
}

// Start each estimate at the planned end of the approach. Never disclose a
// rider's current position, and reject old servers that return a car route.
export async function compare(
	branches: Branch[],
	destinations: number[],
	lastPoint: (step: number) => Promise<Point | undefined>,
	route: (request: Route) => Promise<{
		status: number;
		data?: Leg
	}>,
	signal: AbortSignal,
) {
	const results: Candidate[] = [];
	const points = new Map<number, Point | undefined>();
	for (const b of branches) {
		if (signal.aborted) { return []; }
		if (!points.has(b.step)) { points.set(b.step, await lastPoint(b.step)); }
	}
	for (const id of destinations) {
		const candidate = branches.find(b => b.id === id);
		if (!candidate) { continue; }
		const costs = new Map<number, Cost>();
		const end = points.get(candidate.step);
		for (const branch of branches) {
			if (signal.aborted) { return []; }
			const start = points.get(branch.step);
			if (!start || !end) {
				costs.set(branch.id, { error: "Tracé manquant" });
				continue;
			}
			if (gap(start, end) < 20) {
				costs.set(branch.id, {
					meters: 0,
					seconds: 0,
				});
				continue;
			}
			const { activity } = branch;
			const cycle = activity !== "moto";
			const {
				status, data,
			} = await route({
				start,
				end,
				profile: "fast",
				activity,
				avoidHighways: true,
				avoidTolls: true,
				variant: cycle ? "direct" : undefined,
			});
			if (!data || cycle && !data.cycle || !data.shape?.length || gap(data.shape[0], start) > 50 ||
				gap(data.shape[data.shape.length - 1], end) > 50 || !(data.meters > 0) || !(data.seconds > 0)) {
				costs.set(branch.id, { error: status === 422 ? "Aucun accès compatible" : "Liaison non vérifiée" });
				continue;
			}
			costs.set(branch.id, {
				meters: data.meters,
				seconds: data.seconds,
			});
		}
		results.push({
			step: candidate.step,
			name: candidate.meeting,
			costs,
		});
	}
	return results;
}

import { rideToolPath } from "./rideToolPath";
import {
	useEffect, useRef, useState,
} from "preact/hooks";
import { LocateFixed } from "lucide-preact";
import inks from "../../../app/assets/ride_map/atlas_paper.json";
import { Button } from "../components/Button/Button";
import { TrackPreview } from "../journey/TrackMap";
import { useTheme } from "../theme/context";
import { themeOptions } from "./mapBridge";
import type {
	Atlas, Trace,
} from "./riderProgress";

type AtlasWindow = Window & {
	resetRides(): void;
	addRide(index: number, line: number[][]): void;
	openRides(day: boolean, reduced: boolean, selected: number | null, passes: Atlas["passPoints"],
		paper: {
			colors: typeof inks.day;
			tones: Atlas["tones"];
			visits: Atlas["visits"];
		}, polygons: Atlas["polygons"]): void;
	showRide(index: number | null): void;
	recolorRides(day: boolean, colors: typeof inks.day): void;
	onAtlasEvent?: (event: "ready" | "select" | "failed", index?: number) => void;
};

export function AtlasFrame({
	traces, atlas,
}: {
	traces: Trace[];
	atlas: Atlas;
}) {
	const { dark } = useTheme();
	const iframe = useRef<HTMLIFrameElement>(null);
	const [selected, select] = useState<number | null>(null);
	const [state, setState] = useState<"opening" | "ready" | "failed">("opening");
	const colors = dark ? inks.night : inks.day;

	function focus(index: number | null) {
		select(index);
		if (state === "ready") {
			(iframe.current?.contentWindow as AtlasWindow)?.showRide(index);
		}
	}
	function connect() {
		const frame = iframe.current?.contentWindow as AtlasWindow;
		try {
			const { reduced } = themeOptions(frame, !dark);
			frame.onAtlasEvent = (event, index) => {
				if (frame !== iframe.current?.contentWindow) { return; }
				if (event === "select") {
					if (index != null && traces[index]) {
						frame.showRide(index);
						select(index);
					}
				} else {
					setState(event);
				}
			};
			frame.resetRides();
			for (const [index, trace] of traces.entries()) {
				for (const line of trace.lines) { frame.addRide(index, line); }
			}
			frame.openRides(!dark, reduced, selected, atlas.passPoints, {
				colors,
				tones: atlas.tones,
				visits: atlas.visits,
			}, atlas.polygons);
		} catch {
			setState("failed");
		}
	}
	useEffect(() => {
		if (state !== "opening") { return; }
		const timeout = window.setTimeout(() => setState("failed"), 20000);
		return () => window.clearTimeout(timeout);
	}, [state]);
	useEffect(() => {
		const frame = iframe.current?.contentWindow as AtlasWindow;
		if (frame?.onAtlasEvent) { frame.recolorRides(!dark, colors); }
	}, [dark]);

	return (
		<div className="hb-list">
			<div className="hb-between">
				<label className="hb-field flex-1">
					<select
						aria-label="Trajet sur la carte"
						disabled={state === "opening"}
						value={selected ?? ""}
						onChange={e => focus(e.currentTarget.value === "" ? null : Number(e.currentTarget.value))}
					>
						<option value="">Tous les trajets ({ traces.length })</option>
						{ traces.map((trace, index) =>
							<option key={trace.id} value={index}>{ trace.title || `Trajet ${index + 1}` }</option>) }
					</select>
				</label>
				{ state === "ready" &&
					<Button tone="secondary" onClick={() => focus(selected)}>
						<LocateFixed size={17}/> Recentrer
					</Button> }
				{ state === "opening" && <span role="status">Ouverture de la carte…</span> }
			</div>
			{ state === "failed" ?
				<TrackPreview
					coordinates={selected == null ? traces.flatMap(t => t.lines) : traces[selected].lines}
					retry={() => setState("opening")}
				/> :
				<iframe
					ref={iframe} src={`${rideToolPath}rider.html`} title="Mes routes" className="hb-maps"
					style={{ height: "clamp(20rem, 52dvh, 38rem)" }} onLoad={connect}
				/> }
		</div>
	);
}

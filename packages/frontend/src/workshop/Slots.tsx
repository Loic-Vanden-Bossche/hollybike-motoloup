import {
	CloudRain, Wind, Clock,
} from "lucide-preact";
import { useState } from "preact/hooks";
import { Button } from "../components/Button/Button";
import {
	Field, dateLabel,
} from "../club/shared";
import { distance } from "../journey/metrics";
import {
	instant, localMinute,
} from "../events/eventValues";
import { Comparison } from "./Comparison";
import { useCalculation } from "./calculate";
import {
	type Forecast, type WeatherRoute, type Slot, type Sample, time, slim,
} from "./model";

function wind(sample: Sample) {
	if (sample.wind == null) { return "Vent non couvert"; }
	if (Math.abs(sample.wind) < 1) { return "Vent faible ou de côté"; }
	return `${Math.abs(Math.round(sample.wind))} km/h ${sample.wind < 0 ? "de dos" : "de face"}`;
}
function summary(slot?: Slot) {
	const values = slot?.samples.filter(s => s.rain != null || s.wind != null) ?? [];
	if (!values.length) { return "Non couvert"; }
	const rain = values.filter(s => (s.rain ?? 0) > 0).length;
	const head = values.filter(s => (s.wind ?? 0) >= 1).length;
	const risk = values.filter(s => s.exposed).length;
	return [
		`${values.length}/${slot!.samples.length} passages couverts`,
		`${rain} sous la pluie`,
		`${head} vent de face`,
		risk ? `${risk} à découvert` : null,
	]
		.filter(Boolean)
		.join(" · ");
}
export function Slots({
	routes, start,
}: {
	routes: WeatherRoute[];
	start: number
}) {
	const [hours, set] = useState(() => [start, start + 3600000].map(t => localMinute(new Date(t))));
	const [index, select] = useState(0);
	const [active, change] = useState(0);
	const [stop, highlight] = useState(-1);
	const departures = hours.map(h => instant(h)?.getTime());
	const valid =
		departures.every(t => t != null) && new Set(departures).size === departures.length && routes.length > 0;
	const {
		data, calculate, busy, error,
	} = useCalculation<Forecast>(
		"/roadbooks/slots",
		JSON.stringify([departures, routes]),
	);
	const cell = (i: number, j: number) => data?.slots.find(s => s.route === i && s.departure === departures[j]);
	const slot = cell(active, index);
	const route = routes[active];
	function pick(i: number, j: number) {
		select(j);
		change(i);
		highlight(-1);
	}
	return (
		<div className="hb-stack">
			<h2 className="hb-row">
				<Clock size={19} className="text-teal" /> Comparer les créneaux
			</h2>
			<p className="hb-sub">
				Quelques points arrondis sont transmis à Open-Meteo. Vos horaires publiés et les images du radar restent
				inchangés.
			</p>
			<div className="hb-grid">
				{ hours.map((value, i) =>
					<Field key={i} name={`Départ ${i + 1}`}>
						<input
							type="datetime-local"
							value={value}
							onInput={(e) => {
								const t = e.currentTarget.value;
								set(hours.map((h, k) => i === k ? t : h));
							}}
						/>
					</Field>) }
			</div>
			<div className="hb-row">
				<Button
					tone="secondary"
					disabled={hours.length >= 4 || !valid}
					onClick={() => set([...hours, localMinute(new Date(departures[hours.length - 1]! + 3600000))])}
				>
					Ajouter une heure
				</Button>
				{ hours.length > 1 &&
					<Button tone="secondary" onClick={() => set(hours.slice(0, -1))}>
						Retirer la dernière
					</Button> }
				<Button
					disabled={!valid}
					loading={busy}
					onClick={() => {
						pick(0, 0);
						void calculate({
							routes: routes.map(r => ({
								...r,
								shape: slim(r.shape),
							})),
							departures,
						});
					}}
				>
					Simuler cet horaire
				</Button>
			</div>
			{ !valid && <p role="status">Indiquez des heures de départ valides et distinctes.</p> }
			{ error &&
				<p role="alert" className="text-red">
					{ error }
				</p> }
			{ data &&
				<>
					<small>
						Open-Meteo · consulté le { dateLabel(data.checked) }. Sélectionnez une case pour examiner les passages.
					</small>
					<div className="sm:hidden">
						<Field name="Comparer à ce départ">
							<select value={index} onChange={e => pick(active, +e.currentTarget.value)}>
								{ hours.map((_, j) =>
									<option key={j} value={j}>{ time(departures[j]!, true) }</option>) }
							</select>
						</Field>
					</div>
					<div className="overflow-x-auto">
						<table className="w-full text-left text-sm">
							<thead>
								<tr>
									<th>Tracé</th>
									{ hours.map((_, j) =>
										<th key={j} className={j === index ? "p-2" : "hidden sm:table-cell p-2"}>
											{ time(departures[j]!, true) }
										</th>) }
								</tr>
							</thead>
							<tbody>
								{ routes.map((r, i) =>
									<tr key={i}>
										<th className="pr-3">{ r.name }</th>
										{ hours.map((_, j) =>
											<td key={j} className={j === index ? "p-1" : "hidden sm:table-cell p-1"}>
												<button
													className="hb-item min-w-36 w-full"
													aria-pressed={i === active && j === index}
													onClick={() => pick(i, j)}
												>
													{ cell(i, j) && <strong>Arrivée { time(cell(i, j)!.arrival, true) }</strong> }
													{ summary(cell(i, j)) }
												</button>
											</td>) }
									</tr>) }
							</tbody>
						</table>
					</div>
					{ route &&
						<Comparison
							title={route.name}
							current={[route.shape]}
							places={slot?.samples.map(s => s.point)}
							focus={slot?.samples[stop]?.point}
						/> }
					{ slot?.samples.map((sample, i) =>
						<button key={i} className="hb-item" aria-pressed={stop === i} onClick={() => highlight(i)}>
							<div className="hb-between">
								<strong>
									{ time(sample.at, true) } · { distance(sample.meters) }
								</strong>
								{ sample.exposed && <span className="text-yellow">Passage exposé</span> }
							</div>
							{ sample.wind == null && sample.rain == null ?
								<span>Non couvert</span> :
								<div className="hb-row">
									<Wind size={16} />
									{ wind(sample) } { sample.gust != null && ` · rafales ${Math.round(sample.gust)} km/h` }
									<CloudRain size={16} />
									{ sample.rain == null ? "Pluie non couverte" : `${sample.rain.toLocaleString("fr-FR")} mm` }
								</div> }
						</button>) }
				</> }
		</div>
	);
}

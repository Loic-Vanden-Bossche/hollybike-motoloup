import { useState } from "preact/hooks";
import {
	Mountain, GitCompareArrows,
} from "lucide-preact";
import { Button } from "../components/Button/Button";
import { Card } from "../components/Card/Card";
import {
	Feedback, Field, dateLabel,
} from "../club/shared";
import { practices } from "../club/activities";
import { useApi } from "../utils/useApi";
import {
	type Personal, type Ride, type Comparison, type Measure, shown, length,
} from "./model";
import { Plot } from "./Plot";
import { Bar } from "./Fields";

const indicators = {
	speed: ["Vitesse moyenne", "km/h"],
	seconds: ["Durée", "s"],
	ascent: ["Dénivelé", "m D+"],
	pause: ["Pauses", "s"],
	power: ["Puissance", "W"],
};
function conditions(ride: Ride) {
	return `${dateLabel(ride.start, false)} · ${practices[ride.activity]} · ${ride.electric ? "Avec assistance" : "Sans assistance"} · ${shown(ride.load, "kg")}`;
}
function Report({ path }: { path: string }) {
	const [tick, retry] = useState(0);
	const {
		data, status,
	} = useApi<Comparison>(path, [tick], { parseDates: false });
	const [metric, select] = useState<keyof Measure>("speed");
	if (!data) {
		if (status === 400) {
			return (
				<p role="alert" className="hb-item text-yellow">
					Données de position insuffisantes. Choisissez deux traces GPS ou ajustez la portion de montée.
				</p>
			);
		}
		return <Feedback status={status} retry={() => retry(tick + 1)} />;
	}
	const [label, unit] = indicators[metric];
	const curves = (["first", "second"] as const).map(key => ({
		name: conditions(data[key]),
		points: data.sections.flatMap(s => [
			{
				x: s.from,
				y: s[key]?.[metric],
			},
			{
				x: s.to,
				y: s[key]?.[metric],
			},
		]),
	}));
	return (
		<Card className="hb-stack">
			<div className="hb-between">
				<h2>Depuis le pied de la montée</h2>
				<span className="hb-chip">
					{ length(data.common) } en commun sur { length(data.length) }
				</span>
			</div>
			<Bar done={data.common} target={data.length} label="Portion commune" />
			{ data.common < data.length &&
				<p className="text-yellow">
					Recouvrement partiel. Seules les portions mesurées pendant les deux passages donnent un écart.
				</p> }
			{ (data.first.electric !== data.second.electric || data.first.load !== data.second.load) &&
				<p>Les conditions d’assistance ou de chargement diffèrent entre les deux passages.</p> }
			<Field name="Indicateur par portion">
				<select value={metric} onChange={e => select(e.currentTarget.value as keyof Measure)}>
					{ Object.entries(indicators).map(([id, [text]]) =>
						<option key={id} value={id}>
							{ text }
						</option>) }
				</select>
			</Field>
			<Plot label={label} unit={unit} curves={curves} start="0 m" end={length(data.length)} />
			<div className="overflow-auto">
				<table className="sport-table">
					<thead>
						<tr>
							<th>Depuis le pied</th>
							<th>1er passage</th>
							<th>2e passage</th>
							<th>Écart (2 − 1)</th>
						</tr>
					</thead>
					<tbody>
						{ data.sections.map((s) => {
							const a = s.first?.[metric],
								b = s.second?.[metric];
							return (
								<tr key={s.from}>
									<td>
										{ length(s.from) } – { length(s.to) }
									</td>
									<td>{ shown(a, unit) }</td>
									<td>{ shown(b, unit) }</td>
									<td>{ a == null || b == null ? "—" : shown(b - a, unit, true) }</td>
								</tr>
							);
						}) }
					</tbody>
				</table>
			</div>
		</Card>
	);
}

export function Ascents({ view }: Personal) {
	const available = view.records.filter(r => r.selected && r.activity !== "moto" && !r.indoor && !r.declared);
	const [first, choose] = useState(available[0]?.key);
	const [second, select] = useState(available[1]?.key);
	const [path, compare] = useState("");
	const [error, warn] = useState("");
	const a = available.find(r => r.key === first);
	return (
		<>
			<Card className="hb-stack">
				<h2 className="hb-row">
					<Mountain size={19} className="text-teal" />
					Mes ascensions
				</h2>
				{ available.length < 2 ?
					<p>
						Enregistrez au moins deux sorties à vélo en extérieur sur un même parcours, ou importez-les dans Mes activités.
					</p> :
					<form
						className="hb-stack"
						onInput={() => {
							compare("");
							warn("");
						}}
						onSubmit={(e) => {
							e.preventDefault();
							const f = new FormData(e.currentTarget);
							const from = Math.round(Number(f.get("from")) * 1000),
								to = f.get("to") ? Math.round(Number(f.get("to")) * 1000) : null;
							if (first === second || to != null && to - from < 100) {
								warn("Choisissez deux trajets différents et une montée d’au moins 100 mètres.");
								return;
							}
							const query = new URLSearchParams({
								first,
								second,
								from: String(from),
							});
							if (to != null) {
								query.set("to", String(to));
							}
							compare(`/season/compare?${query}`);
						}}
					>
						<p>
							Choisissez deux sorties. Sur le premier trajet, indiquez où commence et où finit la montée. Les passages sont
							rapprochés dans le même sens à 80 m près.
						</p>
						<div className="sport-split">
							<Field name="Premier passage">
								<select
									value={first}
									onChange={(e) => {
										choose(e.currentTarget.value);
										if (second === e.currentTarget.value) {
											select(first);
										}
									}}
								>
									{ available.map(r =>
										<option key={r.key} value={r.key}>
											{ r.name } · { dateLabel(r.start) }
										</option>) }
								</select>
							</Field>
							<Field name="Deuxième passage">
								<select value={second} onChange={e => select(e.currentTarget.value)}>
									{ available
										.filter(r => r.key !== first)
										.map(r =>
											<option key={r.key} value={r.key}>
												{ r.name } · { dateLabel(r.start) }
											</option>) }
								</select>
							</Field>
						</div>
						<div className="sport-split" key={first}>
							<Field name="Pied de la montée (km)">
								<input name="from" type="number" step="0.001" min={0} defaultValue="0" />
							</Field>
							<Field name="Sommet (km)">
								<input
									name="to"
									type="number"
									step="0.001"
									min={0.1}
									placeholder={a?.meters ? `Fin du parcours · ${length(a.meters)}` : "Fin du parcours"}
								/>
							</Field>
						</div>
						{ error &&
							<p role="alert" className="text-yellow">
								{ error }
							</p> }
						<Button className="justify-self-start" type="submit">
							<GitCompareArrows size={16} />
							Comparer deux passages
						</Button>
					</form> }
			</Card>
			{ path && <Report path={path} key={path} /> }
		</>
	);
}

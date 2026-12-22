import { useState } from "preact/hooks";
import { useApi } from "../utils/useApi";
import { Card } from "../components/Card/Card";
import {
	Feedback, Field,
} from "./shared";
import {
	median, metrics, Rider,
} from "./debriefMetrics";

export function Debrief({ id }: { id: number }) {
	const [tick, retry] = useState(0);
	const [selected, select] = useState(0);
	const {
		data, status,
	} = useApi<Rider[]>(`/user-journeys/${ id }/debrief`, [tick]);
	if (!data) { return status === 404 ? null : <Feedback status={status} retry={() => retry(t => t + 1)} />; }
	const rider = data.find(r => r.id === id);
	if (!rider) { return null; }
	const peers = data.filter(r => r !== rider);
	const other = peers.find(r => r.id === selected);
	const name = (r: Rider) => r.mine ? "Vous" : r.name;
	const { road } = rider;
	const max = Math.max(1, ...road?.sectors ?? []);
	return (
		<Card className="hb-stack">
			<div className="hb-between">
				<div>
					<h2>Débrief de l’étape</h2>
					<small>
						{ name(rider) } · { data.length } trajet{ data.length > 1 ? "s" : "" } enregistré{ data.length > 1 ? "s" : "" }
					</small>
				</div>
				{ !!peers.length &&
					<Field name="Comparer avec">
						<select value={selected} onChange={e => select(Number(e.currentTarget.value))}>
							<option value="0">Médiane des autres</option>
							{ peers.map(r =>
								<option key={r.id} value={r.id}>
									{ name(r) }
								</option>) }
						</select>
					</Field> }
			</div>
			{ road?.sectors.length === 12 &&
				<div className="hb-item">
					<div className="hb-between">
						<strong>Virages par secteur</strong>
						<small>
							{ road.left } à gauche · { road.right } à droite
						</small>
					</div>
					<div className="flex items-end gap-1 h-20">
						{ road.sectors.map((count, i) =>
							<div
								className="flex-1 rounded bg-teal text-center"
								key={i}
								style={{ height: `${Math.max(3, 100 * count / max) }%` }}
								role="img"
								aria-label={`Secteur ${ i + 1 } · ${ count } virages`}
								title={`Secteur ${ i + 1 } · ${ count } virages`}
							/>) }
					</div>
					<div className="hb-between">
						<small>Départ</small>
						<small>Arrivée</small>
					</div>
				</div> }
			<table className="text-right w-full table-fixed">
				<thead>
					<tr>
						<th className="text-left">Indicateur</th>
						<th className="text-teal">{ name(rider) }</th>
						{ !!peers.length && <th>{ other ? name(other) : "Médiane" }</th> }
					</tr>
				</thead>
				<tbody>
					{ metrics.map(([
						label,
						read,
						fmt,
					]) => {
						const print = (v?: number) =>
							v == null ? "—" : fmt ? fmt(v) : v.toLocaleString("fr-FR", { maximumFractionDigits: 1 });
						const compare = other ? read(other) : median(peers.map(read));
						if (read(rider) == null && compare == null) { return null; }
						return (
							<tr className="border-t border-surface-2" key={label}>
								<th className="text-left py-2 font-normal">{ label }</th>
								<td className="font-bold">{ print(read(rider)) }</td>
								{ !!peers.length && <td>{ print(compare) }</td> }
							</tr>
						);
					}) }
				</tbody>
			</table>
			<small>Estimations issues des relevés GPS. Les mesures absentes sont exclues de la médiane.</small>
		</Card>
	);
}

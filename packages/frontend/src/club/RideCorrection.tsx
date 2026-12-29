import { useState } from "preact/hooks";
import {
	Activity, activityOf, practices, speeds,
} from "./activities";
import { Field } from "./shared";
import type { RecordLine } from "./riderProgress";
import { PracticePicker } from "./PracticePicker";
import { Button } from "../components/Button/Button";
import { Modal } from "../components/Modal/Modal";
import { distance } from "../journey/metrics";
import type { Bike } from "./Garage";

export function RideCorrection({
	record, bikes, busy, close, save,
}: {
	record: RecordLine;
	bikes: Bike[];
	busy: boolean;
	close: () => void;
	save: (body: object) => void;
}) {
	const previous = activityOf(record.activity);
	const [activity, select] = useState<Activity>(previous);
	const [bike, setBike] = useState(record.bike ?? 0);
	const { cycle } = record;
	const [name, rename] = useState(typeof cycle?.name === "string" ? cycle.name : "");
	const [electric, assist] = useState(cycle?.electric === true);
	const [load, weigh] = useState(String(cycle?.load ?? 0));
	const motor = activity === "moto";
	const machine = bikes.find(b => b.id === bike);
	const title = motor ? machine ? `${machine.spec.brand} ${machine.spec.model}` : "Sans moto" : name.trim() || "Sans vélo attribué";
	return (
		<Modal visible title="Corriger l’activité" setVisible={() => { if (!busy) { close(); } }}>
			<form
				onSubmit={(e) => {
					e.preventDefault();
					if (busy) { return; }
					save({
						activity,
						bike: motor ? bike : 0,
						cycle: motor ? undefined : {
							...cycle,
							...!electric && {
								assistance: undefined,
								charge: undefined,
								batteryWh: undefined,
							},
							name: name.trim() || undefined,
							activity,
							load: Number(load),
							electric,
							kph: previous === activity && cycle?.kph ? cycle.kph : speeds[activity],
						},
					});
				}}
			>
				<fieldset disabled={busy} className="hb-stack">
					<p className="font-semibold">{ record.title || "Trajet personnel" }</p>
					<PracticePicker value={activity} onSelect={select}/>
					{ motor ?
						<Field name="Moto du trajet">
							<select value={bike} onChange={e => setBike(+e.currentTarget.value)}>
								<option value="0">Sans moto</option>
								{ bikes.map(b => <option key={b.id} value={b.id}>{ b.spec.brand } { b.spec.model }{ b.archived && " (archivée)" }</option>) }
							</select>
						</Field> :
						<>
							<Field name="Vélo (facultatif)">
								<input value={name} onInput={e => rename(e.currentTarget.value)} maxLength={80} placeholder="Ex. Vélo de location"/>
							</Field>
							<Field name="Bagages (kg)">
								<input required type="number" min={0} step="0.1" max={150} value={load} onInput={e => weigh(e.currentTarget.value)}/>
							</Field>
							<label className="min-h-11 flex items-center"><input type="checkbox" checked={electric} onChange={e => assist(e.currentTarget.checked)}/>Assistance électrique</label>
						</> }
					<div className="hb-item" role="status">
						<strong>{ distance(record.meters ?? undefined) } · { practices[previous] } → { practices[activity] }</strong>
						<p>{ title }</p>
						<small>Le kilométrage sera réaffecté. Les points GPS d’origine restent intacts.</small>
						{ motor && cycle && <small>L’équipement vélo et les corrections de portage de ce trajet seront retirés.</small> }
					</div>
					<Button type="submit" loading={busy}>Confirmer la correction</Button>
				</fieldset>
			</form>
		</Modal>
	);
}

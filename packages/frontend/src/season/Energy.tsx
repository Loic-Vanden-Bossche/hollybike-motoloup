import { useState } from "preact/hooks";
import {
	Fuel, BatteryCharging, Plus, Trash2,
} from "lucide-preact";
import { toast } from "react-toastify";
import {
	Field, dateLabel,
} from "../club/shared";
import { Button } from "../components/Button/Button";
import { Card } from "../components/Card/Card";
import { useEventDecision } from "../events/EventDecision";
import {
	euros, cents, instant, localMinute,
} from "../events/eventValues";
import {
	type Personal, type Bike, type Reading, shown,
} from "./model";

function ReadingForm({
	bike,
	last,
	send,
	busy,
	close,
}: Personal & {
	bike: Bike;
	last?: Reading;
	close: () => void;
}) {
	const moto = bike.activity === "moto";
	const [error, warn] = useState("");
	const [full, set] = useState(false);
	return (
		<Card className="hb-stack">
			<h2>{ moto ? "Plein de carburant" : "Recharge du vélo" }</h2>
			{ last &&
				<small>
					Dernier relevé le { dateLabel(last.at) } · { shown(last.odometer, "km") }
				</small> }
			<form
				className="hb-stack"
				onSubmit={async (e) => {
					e.preventDefault();
					const f = new FormData(e.currentTarget);
					const at = instant(String(f.get("at")))?.getTime();
					const cost = cents(String(f.get("cost")));
					const odometer = Number(f.get("km"));
					if (at == null || cost == null || last && (last.at >= at || odometer < last.odometer)) {
						warn("Vérifiez le montant, la chronologie et le compteur kilométrique.");
						return;
					}
					const before = moto ? null : Number(f.get("before")),
						after = moto ? null : Number(f.get("after"));
					if (before != null && after != null && after <= before) {
						warn("Le niveau de batterie doit augmenter après la recharge.");
						return;
					}
					const reading: Reading = {
						id: 0,
						at,
						bike: bike.key,
						cost,
						odometer,
						full: moto ? full : after === 100,
						before,
						after,
						amount: f.get("amount") ? Number(f.get("amount")) : null,
						forecast: f.get("forecast") ? Number(f.get("forecast")) : null,
					};
					if (
						await send({
							action: "reading",
							reading,
						})
					) {
						close();
						toast.success("Relevé enregistré.");
					}
				}}
			>
				<div className="sport-split">
					<Field name="Date et heure">
						<input type="datetime-local" name="at" defaultValue={localMinute(new Date())} required />
					</Field>
					<Field name="Compteur kilométrique (km)">
						<input type="number" step="0.001" min={last?.odometer ?? 0} name="km" max={10000000} required />
					</Field>
					<Field name={moto ? "Quantité (L)" : "Énergie rechargée (Wh) · facultative"}>
						<input
							name="amount"
							type="number"
							step={moto ? "0.001" : "0.01"}
							min={moto ? 0.001 : 0.01}
							max={moto ? 500 : 5000}
							required={moto}
						/>
					</Field>
					<Field name="Dépense (€)">
						<input name="cost" type="number" step="0.01" min={0} max={1000000} required />
					</Field>
					{ !moto &&
						<>
							<Field name="Batterie avant (%)">
								<input name="before" type="number" min={0} max={99} required />
							</Field>
							<Field name="Batterie après (%)">
								<input name="after" type="number" min={1} max={100} required />
							</Field>
						</> }
					<Field name="Prévision au prochain départ (km) · facultative">
						<input name="forecast" type="number" min={0} max={50000} step="0.1" />
					</Field>
				</div>
				{ moto ?
					<label className="hb-row">
						<input type="checkbox" checked={full} onChange={e => set(e.currentTarget.checked)} />
						Plein complet · laissez décoché pour un plein partiel
					</label> :
					<small>Si l’énergie est inconnue, laissez la quantité vide. La dépense sera comptée.</small> }
				{ error &&
					<p role="alert" className="text-red">
						{ error }
					</p> }
				<div className="hb-row">
					<Button type="submit" disabled={busy}>
						Enregistrer le relevé
					</Button>
					<Button type="button" tone="secondary" onClick={close}>
						Annuler
					</Button>
				</div>
			</form>
		</Card>
	);
}

export function Energy({
	bike, ...props
}: Personal & { bike: Bike }) {
	const {
		view, busy, send,
	} = props;
	const {
		ask, dialog,
	} = useEventDecision();
	const readings = view.readings.filter(r => r.bike === bike.key).sort((a, b) => b.at - a.at);
	const usage = view.consumptions.find(c => c.bike === bike.key);
	const [adding, show] = useState(false);
	const moto = bike.activity === "moto";
	const unit = moto ? "L/100 km" : "Wh/km";
	const Icon = moto ? Fuel : BatteryCharging;
	return (
		<>
			{ dialog }
			<Card className="hb-stack">
				<div className="hb-between">
					<h2 className="hb-row">
						<Icon className="text-teal" size={21} />
						{ moto ? "Pleins" : "Recharges" } · { bike.name }
					</h2>
					{ !adding &&
						<Button onClick={() => show(true)}>
							<Plus size={16} />
							Ajouter un relevé
						</Button> }
				</div>
				<div className="ride-stats">
					<div>
						<strong>{ euros(usage?.spent ?? 0) }</strong>Dépenses connues
					</div>
					<div>
						<strong>{ shown(usage?.rate, unit) }</strong>Consommation
					</div>
					<div>
						<strong>{ shown(usage?.range, "km") }</strong>Autonomie estimée
					</div>
				</div>
				{ usage?.rate != null ?
					<div className="hb-item">
						<strong>
							Dernier calcul · { usage.count } relevés sur { shown(usage.distance, "km") }
						</strong>
						<p>Écart avec la prévision de départ · { shown(usage.delta, "km", true) }</p>
						<small>
							Profil actuel · { shown(bike.estimate, unit) } · Capacité · { shown(bike.capacity, moto ? "L" : "Wh") }
						</small>
						<Button
							className="justify-self-start"
							tone="secondary"
							disabled={busy}
							onClick={async () => {
								if (
									await ask({
										title: "Ajuster le profil ?",
										description: `Utiliser ${shown(usage.rate, unit)} pour ${bike.name} dans ${moto ? "la fiche de la moto" : "le profil de la saison"}. Les sorties passées restent inchangées.`,
										action: "Confirmer l’ajustement",
									})
								) {
									if (
										await send({
											action: "adjust",
											bike,
										})
									) {
										toast.success("Consommation du profil mise à jour.");
									}
								}
							}}
						>
							Ajuster le profil
						</Button>
					</div> :
					<small>
						{ moto ?
							"Le calcul demande deux pleins complets séparés par des kilomètres. Les pleins partiels sont inclus entre ces deux dates." :
							"Le calcul demande deux niveaux de charge successifs, une distance parcourue et l’énergie mesurée de la dernière recharge." }
					</small> }
				{ usage && usage.trips.length > 0 &&
					<details className="hb-item">
						<summary>Coût estimé par trajet · { usage.trips.length }</summary>
						<p className="hb-sub">Part calculée selon la distance de chaque trajet entre les relevés.</p>
						{ usage.trips.map(t =>
							<p className="hb-between" key={t.key}>
								<span>{ view.records.find(r => r.key === t.key)?.name }</span>
								<strong>{ euros(t.cost) }</strong>
							</p>) }
					</details> }
			</Card>
			{ adding && <ReadingForm {...props} bike={bike} last={readings[0]} close={() => show(false)} /> }
			{ !!readings.length &&
				<Card className="hb-list">
					<h3>Historique des relevés</h3>
					{ readings.map(r =>
						<div key={r.id} className="hb-item">
							<div className="hb-between">
								<strong>
									{ dateLabel(r.at) } · { shown(r.odometer, "km") }
								</strong>
								<button
									type="button"
									disabled={busy}
									className="ui-trigger p-3 text-red"
									aria-label="Supprimer le relevé"
									onClick={async () => {
										if (
											await ask({
												title: "Supprimer ce relevé ?",
												description: "Les dépenses et la consommation seront recalculées.",
												danger: true,
												action: "Supprimer",
											})
										) {
											await send({
												action: "removeReading",
												id: r.id,
											});
										}
									}}
								>
									<Trash2 size={16} />
								</button>
							</div>
							<p>
								{ moto ? r.full ? "Plein complet" : "Plein partiel" : `${r.before} % → ${r.after} %` } ·{ " " }
								{ shown(r.amount, moto ? "L" : "Wh") } · { euros(r.cost) }
							</p>
							{ r.forecast != null && <small>Prévision au départ · { shown(r.forecast, "km") }</small> }
						</div>) }
				</Card> }
		</>
	);
}

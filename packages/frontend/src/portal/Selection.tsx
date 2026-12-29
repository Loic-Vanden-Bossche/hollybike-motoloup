import { Link } from "react-router-dom";
import {
	Bell, ChevronRight, SlidersHorizontal,
} from "lucide-preact";
import { toast } from "react-toastify";
import {
	practices, Activity, effort, technical,
} from "../club/activities";
import {
	dateLabel, Feedback, Field,
} from "../club/shared";
import { useEventDecision } from "../events/EventDecision";
import { Button } from "../components/Button/Button";
import { Card } from "../components/Card/Card";
import { usePanel } from "./usePanel";
import {
	civilTime, minutes,
} from "./model";

type Filter = {
	activities: Activity[];
	days: number[];
	from?: number;
	until?: number;
	minutes?: number;
	effort?: keyof typeof effort;
	technical?: keyof typeof technical;
	climb?: number;
	water?: number;
};
type Matches = {
	filter: Filter;
	subscribed: boolean;
	rides: {
		event: number;
		name: string;
		activity: Activity;
		start: number;
		matched: number;
		total: number;
		unknown: string[];
		available: boolean;
	}[];
	relax?: keyof Filter;
};
const labels = {
	activities: "Pratiques",
	days: "Jours",
	from: "Départ après",
	until: "Départ avant",
	minutes: "Durée maximale (min)",
	effort: "Effort maximal",
	technical: "Difficulté maximale",
	climb: "Montée maximale (m)",
	water: "Distance entre points d’eau (m)",
};
const days = [
	"Lun.",
	"Mar.",
	"Mer.",
	"Jeu.",
	"Ven.",
	"Sam.",
	"Dim.",
];
function filterFrom(form: FormData) {
	const number = (k: string) => form.get(k) ? Number(form.get(k)) : null;
	return {
		activities: form.getAll("activities"),
		days: form.getAll("days").map(Number),
		from: minutes(form.get("from")),
		until: minutes(form.get("until")),
		minutes: number("minutes"),
		climb: number("climb"),
		water: number("water"),
		technical: form.get("technical") || null,
		effort: form.get("effort") || null,
	};
}

export function Selection() {
	const {
		data, status, busy, refresh, send,
	} = usePanel<Matches>("/club/selection");
	const {
		ask, dialog,
	} = useEventDecision();
	if (!data) {
		return <Feedback status={status} retry={refresh} />;
	}
	const {
		rides, relax,
	} = data;
	// Kotlin omits empty lists with default values.
	const filter: Filter = {
		...data.filter,
		activities: data.filter.activities ?? [],
		days: data.filter.days ?? [],
	};
	const summary =
		[
			...filter.activities.map(a => practices[a]),
			...filter.days.map(d => days[d - 1]),
			filter.from != null && `Après ${civilTime(filter.from)}`,
			filter.until != null && `Avant ${civilTime(filter.until)}`,
			filter.minutes && `${filter.minutes} min maximum`,
			filter.effort && `Effort · ${effort[filter.effort]}`,
			filter.technical && `Technique · ${technical[filter.technical]}`,
			filter.climb && `Montée ≤ ${filter.climb} m`,
			filter.water && `Eau tous les ${filter.water} m`,
		]
			.filter(Boolean)
			.join(" · ");
	return (
		<div className="hb-stack">
			{ dialog }
			<Card className="hb-stack">
				<div className="hb-between">
					<h2 className="hb-row">
						<SlidersHorizontal size={18} />
						Filtres de sorties
					</h2>
					<small>Privés · Heures de Paris</small>
				</div>
				<form
					className="hb-list"
					key={JSON.stringify(filter)}
					onSubmit={(e) => {
						e.preventDefault();
						void send({
							action: "preview",
							filter: filterFrom(new FormData(e.currentTarget)),
						});
					}}
				>
					<fieldset className="hb-row">
						<legend>Pratiques</legend>
						{ Object.entries(practices).map(([v, name]) =>
							<label key={v} className="inline-flex items-center min-h-11">
								<input
									name="activities"
									type="checkbox"
									value={v}
									defaultChecked={filter.activities.includes(v as Activity)}
								/>
								{ name }
							</label>) }
					</fieldset>
					<fieldset className="hb-row">
						<legend>Disponibilités</legend>
						{ days.map((name, i) =>
							<label key={name} className="inline-flex items-center min-h-11">
								<input name="days" type="checkbox" value={i + 1} defaultChecked={filter.days.includes(i + 1)} />
								{ name }
							</label>) }
					</fieldset>
					<div className="hb-grid">
						{ (["from", "until"] as const).map(k =>
							<Field key={k} name={labels[k]}>
								<input type="time" name={k} defaultValue={civilTime(filter[k])} />
							</Field>) }
						<Field name={labels.minutes}>
							<input name="minutes" type="number" min={1} max={10080} placeholder="Sans limite" defaultValue={filter.minutes ?? ""} />
						</Field>
					</div>
					<details>
						<summary>Difficulté et ravitaillement</summary>
						<div className="hb-grid">
							{ (["effort", "technical"] as const).map(k =>
								<Field key={k} name={labels[k]}>
									<select name={k} defaultValue={filter[k] ?? ""}>
										<option value="">Tous niveaux</option>
										{ Object.entries(k === "technical" ? technical : effort).map(([v, label]) =>
											<option key={v} value={v}>
												{ label }
											</option>) }
									</select>
								</Field>) }
							{ (["climb", "water"] as const).map(k =>
								<Field key={k} name={labels[k]}>
									<input type="number" min={1} max={1000000} name={k} defaultValue={filter[k] ?? ""} />
								</Field>) }
						</div>
					</details>
					<div className="hb-row">
						<Button type="submit" loading={busy}>
							Voir les sorties
						</Button>
						<Button type="button" disabled={busy} tone="secondary" onClick={refresh}>
							Recharger ma recherche
						</Button>
					</div>
				</form>
			</Card>
			<Card className="hb-stack">
				<h2>
					{ rides.length } sortie{ rides.length > 1 ? "s" : "" } · { summary || "Toutes les sorties" }
				</h2>
				<div className="hb-row">
					{ data.subscribed ?
						<>
							<span className="hb-chip">
								<Bell />
								Alerte active
							</span>
							<Button
								tone="secondary"
								disabled={busy}
								onClick={async () => {
									if (await send({ action: "remove" })) {
										toast.success("Alerte supprimée");
									}
								}}
							>
								Me désabonner
							</Button>
						</> :
						!summary ? <small>Choisissez au moins un filtre pour créer une alerte.</small> :
							<Button
								tone="secondary"
								disabled={busy}
								onClick={async () => {
									if (
										await ask({
											title: "Créer une alerte ?",
											description:
												<>
													<p>{ summary }</p>
													<p>
														Une notification par sortie dès qu’une place est disponible et que tous les critères sont confirmés. Cette recherche
														remplacera votre alerte précédente.
													</p>
												</>,
											action: "Activer",
										}) &&
									await send({
										action: "save",
										filter,
									})
									) {
										toast.success("Alerte activée");
									}
								}}
							>
								<Bell size={16} />
								Créer une alerte
							</Button> }
				</div>
				{ !rides.length && <p>Aucune sortie ne correspond à ces critères.</p> }
				{ !rides.length && relax &&
					<Button
						disabled={busy}
						tone="secondary"
						onClick={() =>
							send({
								action: "preview",
								filter: {
									...filter,
									[relax]: relax === "days" || relax === "activities" ? [] : null,
								},
							})}
					>
						Retirer « { labels[relax] } »
					</Button> }
				{ rides.map(r =>
					<div key={r.event} className="hb-item">
						<div className="hb-between">
							<Link className="hb-row min-h-11" to={`/balades/${r.event}?onglet=filtres`}>
								{ r.name }
								<ChevronRight size={16} />
							</Link>
							<span className="hb-chip">{ r.available ? "Places disponibles" : "Complet" }</span>
						</div>
						<span>
							{ dateLabel(r.start) } · { practices[r.activity] }
						</span>
						{ r.total > 0 &&
							<small>
								{ r.matched } critère{ r.matched > 1 ? "s" : "" } sur { r.total }
								{ r.unknown.length ? ` · ${r.unknown.join(" · ")}` : "" }
							</small> }
					</div>) }
			</Card>
		</div>
	);
}

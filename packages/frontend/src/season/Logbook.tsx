import {
	useEffect, useState, useRef,
} from "preact/hooks";
import { useSearchParams } from "react-router-dom";
import { toast } from "react-toastify";
import {
	FileUp, CalendarCheck,
} from "lucide-preact";
import { Button } from "../components/Button/Button";
import { Card } from "../components/Card/Card";
import {
	Feedback, Field, dateLabel, problem,
} from "../club/shared";
import {
	practices, activities,
} from "../club/activities";
import {
	apiRaw, useApi,
} from "../utils/useApi";
import { FitDownload } from "./FitDownload";
import { Plot } from "./Plot";
import {
	type ActivityDetail,
	type FitPreview,
	type Personal,
	type Ride,
	type Season,
	type Sensor,
	channels,
	metrics,
	validMean,
	shown,
	duration,
	length,
	sources,
	rideTotals,
} from "./model";

function SensorReview({ items }: { items: ActivityDetail[] }) {
	const entries = Object.keys(channels) as Sensor[];
	const available = entries.filter(key => items.some(item => item.samples.some(p => p[key] != null)));
	const [selection, choose] = useState<Sensor>();
	const metric = selection && available.includes(selection) ? selection : available[0];
	const from = Math.min(...items.map(d => d.record.start));
	const curves = items.map(({
		record, samples,
	}) => ({
		name: `${sources[record.source]} · ${record.device || record.name}`,
		points: samples.map(p => ({
			x: (record.start - from) / 1000 + p.seconds,
			y: p[metric],
		})),
	}));
	const extent = curves.flatMap(c => c.points.map(p => p.x));
	return (
		<div className="hb-stack">
			{ available.length ?
				<>
					<Field name="Mesure à comparer">
						<select value={metric} onChange={e => choose(e.currentTarget.value as Sensor)}>
							{ available.map(k =>
								<option key={k} value={k}>
									{ channels[k] }
								</option>) }
						</select>
					</Field>
					<Plot
						label={channels[metric]}
						unit={metrics[metric]}
						curves={curves}
						start={dateLabel(from + 1000 * Math.min(...extent))}
						end={dateLabel(from + 1000 * Math.max(...extent))}
					/>
					<small>
						Les courbes suivent les heures d’enregistrement. Les lacunes restent vides et ne comptent pas dans les moyennes.
					</small>
				</> :
				<p>Aucune mesure de capteur disponible.</p> }
			<div className="overflow-auto">
				<table className="sport-table">
					<thead>
						<tr>
							<th>Mesures disponibles</th>
							{ items.map(d =>
								<th key={d.record.key}>{ sources[d.record.source] }</th>) }
						</tr>
					</thead>
					<tbody>
						{ entries.map(k =>
							<tr key={k}>
								<td>{ channels[k] } · moyenne</td>
								{ items.map(d =>
									<td key={d.record.key}>{ shown(validMean(d.samples.map(s => s[k])), metrics[k]) }</td>) }
							</tr>) }
						<tr>
							<td>Points GPS</td>
							{ items.map(d =>
								<td key={d.record.key}>{ d.samples.filter(s => s.lon != null && s.lat != null).length }</td>) }
						</tr>
					</tbody>
				</table>
			</div>
		</div>
	);
}
export function ActivitySamples({
	ride, compared,
}: {
	ride: Ride;
	compared?: ActivityDetail
}) {
	const [tick, retry] = useState(0);
	const {
		data, status,
	} = useApi<ActivityDetail>(`/season/record?key=${encodeURIComponent(ride.key)}`, [tick], { parseDates: false });
	if (!data) {
		return <Feedback status={status} retry={() => retry(tick + 1)} />;
	}
	return <SensorReview items={compared ? [data, compared] : [data]} />;
}

function Summary({ ride }: { ride: Ride }) {
	return (
		<div className="hb-list">
			<div className="hb-row">
				<strong>{ ride.name }</strong>
				<span className="hb-chip">{ sources[ride.source] }</span>
				{ ride.indoor && <span className="hb-chip">En intérieur</span> }
			</div>
			<span>
				{ dateLabel(ride.start) } · { practices[ride.activity] }
			</span>
			<small>
				{ ride.device || "Appareil non renseigné" } · { duration(ride.seconds) } · { length(ride.meters) }
				{ ride.declared && " · Déclaré" }
			</small>
		</div>
	);
}

function Import({
	view, refresh,
}: {
	view: Season;
	refresh: () => void
}) {
	const [preview, set] = useState<{
		data: FitPreview;
		file: File;
		revision: number;
	}>();
	const [busy, wait] = useState(false);
	const [error, warn] = useState("");
	const [selected, compare] = useState("");
	const [confirmed, confirm] = useState(false);
	const controller = useRef<AbortController | null>(null);
	useEffect(() => () => controller.current?.abort(), []);
	function cancel() {
		controller.current?.abort();
		wait(false);
		compare("");
		set(undefined);
		confirm(false);
		warn("");
	}
	async function run(file: File, save = false) {
		if (busy) {
			return;
		}
		if (!file.size || file.size > 4194304) {
			warn("Choisissez une activité FIT complète de 4 Mio maximum.");
			return;
		}
		const req = new AbortController();
		controller.current = req;
		wait(true);
		warn("");
		const options = {
			body: file,
			method: "POST",
			parseDates: false,
			signal: req.signal,
			retryIfUnauthorized: false,
		};
		const type = "application/octet-stream";
		if (!save) {
			const result = await apiRaw<FitPreview>("/season/importPreview", type, options);
			if (req.signal.aborted) {
				return;
			}
			if (result.data) {
				set({
					data: result.data,
					file,
					revision: view.revision,
				});
				compare(result.data.matches[0]?.key ?? "");
				confirm(false);
			} else {
				warn(result.status === 400 ? "Fichier FIT incomplet ou illisible. Votre carnet reste intact." : problem(result.status));
			}
		} else if (preview) {
			const suffix = selected ? `&replace=${encodeURIComponent(selected)}` : "";
			const result = await apiRaw<Season>(`/season/import?revision=${preview.revision}${suffix}`, type, options);
			if (req.signal.aborted) {
				return;
			}
			if (result.data) {
				cancel();
				refresh();
				toast.success("Activité enregistrée dans votre saison.");
			} else if (result.status === 409) {
				cancel();
				refresh();
				warn("Le carnet a changé. Relisez le fichier avant de continuer.");
			} else {
				warn(problem(result.status));
			}
		}
		wait(false);
	}
	const match = preview?.data.matches.find(r => r.key === selected);
	return (
		<Card className="hb-stack">
			<div className="hb-between">
				<h2>Importer une activité</h2>
				{ !preview &&
					<label className="ui-button ride-primary px-4 py-3 inline-flex gap-2 items-center cursor-pointer focus-within:ring-2">
						<FileUp size={17} />
						Choisir un fichier FIT
						<input
							className="sr-only"
							type="file"
							accept=".fit"
							disabled={busy}
							onChange={(e) => {
								const file = e.currentTarget.files?.[0];
								e.currentTarget.value = "";
								if (file) {
									void run(file);
								}
							}}
						/>
					</label> }
			</div>
			{ !preview &&
				<small>
					Fichier FIT d’une montre ou d’un compteur de 4 Mio maximum. Vérifiez les correspondances avant l’ajout au carnet
					privé.
				</small> }
			{ busy && <p role="status">Traitement du fichier…</p> }
			{ error &&
				<p role="alert" className="text-red">
					{ error }
				</p> }
			{ preview &&
				<>
					<div className="hb-item">
						<Summary ride={preview.data.record} />
					</div>
					{ preview.data.duplicate ?
						<p role="status">Ce fichier est déjà dans votre carnet. Vous n’avez rien à ajouter.</p> :
						<>
							{ !!preview.data.matches.length &&
								<>
									<h3>Comparer les enregistrements</h3>
									<Field name="Activités proches">
										<select
											value={selected}
											disabled={busy}
											onChange={(e) => {
												compare(e.currentTarget.value);
												confirm(false);
											}}
										>
											{ preview.data.matches.map(r =>
												<option key={r.key} value={r.key}>
													{ r.name } · { dateLabel(r.start) }
												</option>) }
											<option value="">Il s’agit d’une autre activité</option>
										</select>
									</Field>
									{ match &&
										<>
											<div className="hb-item">
												<Summary ride={match} />
											</div>
											<ActivitySamples key={match.key} ride={match} compared={preview.data} />
											<p>
												Une seule source comptera pour votre saison et votre matériel. Les données de l’autre source ne seront
												pas fusionnées.
											</p>
										</> }
									<label className="hb-row">
										<input type="checkbox" checked={confirmed} onChange={e => confirm(e.currentTarget.checked)} />
										{ match ?
											"Retenir le fichier FIT pour ce trajet et écarter la source précédente des cumuls." :
											"Confirmer qu’il s’agit de deux activités distinctes." }
									</label>
								</> }
							{ !preview.data.matches.length && <SensorReview items={[preview.data]} /> }
							<Button
								className="justify-self-start"
								disabled={busy || !!preview.data.matches.length && !confirmed}
								onClick={() => run(preview.file, true)}
							>
								{ match ? "Conserver le fichier FIT" : "Ajouter cette activité" }
							</Button>
						</> }
					<Button className="justify-self-start" tone="secondary" onClick={cancel}>
						{ match && !preview.data.duplicate ? "Garder l’enregistrement actuel" : "Fermer" }
					</Button>
				</> }
		</Card>
	);
}

export function Logbook({
	view, refresh,
}: Personal & { refresh: () => void }) {
	const [params, change] = useSearchParams();
	const entry = params.get("activite");
	const [chosen, select] = useState("");
	const [practice, choose] = useState("");
	const [source, filter] = useState("");
	const [limit, more] = useState(20);
	if (entry) {
		const ride = view.records.find(r => r.key === entry);
		return (
			<Card className="hb-stack">
				<div className="hb-between">
					<h2>Carnet sportif</h2>
					<Button tone="secondary" onClick={() => change({ vue: "activites" })}>Toutes les activités</Button>
				</div>
				{ ride ?
					<>
						<div className="hb-between">
							<Summary ride={ride} />
							<FitDownload record={ride.key} />
						</div>
						{ !ride.selected && <p>Source écartée des cumuls de la saison et du matériel.</p> }
						<ActivitySamples ride={ride} />
					</> :
					<p>Ce trajet n’est plus disponible dans le carnet sportif.</p> }
			</Card>
		);
	}
	const visible = view.records
		.filter(r =>
			(!practice || r.activity === practice) &&
				(source === "excluded" ? !r.selected : r.selected && (!source || source === r.source)))
		.sort((a, b) => b.start - a.start);
	const total = rideTotals(visible);
	return (
		<>
			<Import view={view} refresh={refresh} />
			<Card className="hb-stack">
				<div className="hb-between">
					<h2 className="hb-row">
						<CalendarCheck size={19} className="text-teal" />
						Carnet sportif
					</h2>
					<small>Une seule source par activité retenue</small>
				</div>
				<div className="hb-grid">
					<Field name="Pratique">
						<select value={practice} onChange={e => choose(e.currentTarget.value)}>
							<option value="">Toutes les pratiques</option>
							{ activities.map(a =>
								<option key={a} value={a}>
									{ practices[a] }
								</option>) }
						</select>
					</Field>
					<Field name="Source">
						<select value={source} onChange={e => filter(e.currentTarget.value)}>
							<option value="">Activités retenues</option>
							{ Object.entries(sources).map(([k, label]) =>
								<option key={k} value={k}>
									{ label }
								</option>) }
							<option value="excluded">Sources écartées</option>
						</select>
					</Field>
				</div>
				{ source === "excluded" ?
					<small>Ces enregistrements restent consultables sans contribuer au total.</small> :
					<div className="ride-stats">
						<div>
							<strong>{ total.count }</strong>Activités
						</div>
						<div>
							<strong>{ length(total.meters) }</strong>Dehors · mesuré
						</div>
						<div>
							<strong>{ duration(total.indoor) }</strong>En intérieur
						</div>
					</div> }
				{ !visible.length && <p>Aucune activité pour cette sélection.</p> }
				{ visible.slice(0, limit).map(r =>
					<div key={r.key} className="hb-item" data-active={chosen === r.key}>
						<div className="hb-between">
							<Summary ride={r} />
							<div className="hb-row">
								<Button tone="secondary" onClick={() => select(chosen === r.key ? "" : r.key)}>
									{ chosen === r.key ? "Fermer" : "Mesures" }
								</Button>
								<FitDownload record={r.key} />
							</div>
						</div>
						{ chosen === r.key && <ActivitySamples ride={r} /> }
					</div>) }
				{ visible.length > limit &&
					<Button tone="secondary" onClick={() => more(limit + 20)}>
						Afficher la suite
					</Button> }
			</Card>
		</>
	);
}

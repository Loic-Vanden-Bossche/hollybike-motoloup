import { Picture } from "../theme/Picture";
import {
	useState, useEffect,
} from "preact/hooks";
import { Link } from "react-router-dom";
import {
	Bike as Bicycle, Motorbike, Plus, Wrench, Check, Archive, ArchiveRestore, ArrowLeft,
} from "lucide-preact";
import { toast } from "react-toastify";
import { Button } from "../components/Button/Button";
import { Card } from "../components/Card/Card";
import {
	useApi, api,
} from "../utils/useApi";
import { useEventDecision } from "../events/EventDecision";
import { useUser } from "../user/useUser";
import {
	Field, Feedback, Tabs, dateLabel, picture, useAction,
} from "./shared";
import { AtlasFrame } from "./AtlasFrame";
import { RiderBadges } from "./RiderBadges";
import { AtlasTrace } from "./atlas";
import {
	Atlas, outing, RecordLine, Trace, cycleGroups, filterRecords,
} from "./riderProgress";
import {
	activityOf, practices,
} from "./activities";
import { usePersonalRecords } from "./usePersonalRecords";
import { setGarageName } from "./useGarageName";
import { RideCorrection } from "./RideCorrection";
import { Maintenance } from "./Maintenance";
import { distance } from "../journey/metrics";

export type Bike = {
	id: number;
	active: boolean;
	archived?: boolean;
	services?: number | null;
	photo?: string;
	spec: {
		brand: string;
		model: string;
		year?: number | null;
		cc?: number | null;
		tankDl?: number | null;
		consumptionDl?: number | null;
		fuel?: string | null;
	};
};
type GarageBook = {
	owner: number;
	bikes: Bike[];
	records: RecordLine[];
	companions: number
};
const title = (b: Bike) => `${b.spec.brand } ${ b.spec.model}`;
function specifications({ spec }: Bike) {
	return [
		spec.year,
		spec.cc == null ? null : `${spec.cc} cm³`,
		spec.fuel,
		spec.tankDl == null ? null : `${(spec.tankDl / 10).toLocaleString("fr-FR")} L`,
		spec.consumptionDl == null ? null : `${(spec.consumptionDl / 10).toLocaleString("fr-FR")} L/100 km`,
	].filter(Boolean).join(" · ");
}

function AtlasMap({ book }: { book: GarageBook }) {
	const { records } = book;
	const [tick, retry] = useState(0);
	const [traces, load] = useState<AtlasTrace[]>([]);
	const [regions, show] = useState<Atlas>();
	const [error, fail] = useState("");
	const [progress, count] = useState(0);
	useEffect(() => {
		if (!records.length) { return; }
		const controller = new AbortController();
		const { signal } = controller;
		let worker: Worker | undefined;
		const unavailable = () => fail("Analyse géographique indisponible.");
		async function read() {
			const result: AtlasTrace[] = [];
			for (let i = 0; i < records.length; i += 16) {
				const page = records.slice(i, i + 16);
				const ids = page.map(r => r.id);
				const r = await api<Trace[]>(`/rider/outlines?ids=${ids.join(",")}`, { signal });
				if (signal.aborted) { return; }
				if (!r.data) {
					fail("Carte du carnet indisponible.");
					return;
				}
				const byId = new Map(r.data.map(t => [t.id, t.lines]));
				for (const record of page) {
					const lines = byId.get(record.id)?.filter(l => l.length > 1);
					if (lines?.length) {
						result.push({
							id: record.id,
							title: record.title,
							event: record.event,
							lines,
						});
					}
				}
				count(i + ids.length);
			}
			if (!result.length) {
				fail("Aucun tracé GPS disponible pour ces trajets.");
				return;
			}
			load(result);
			worker = new Worker(new URL("./regions.worker.ts", import.meta.url), { type: "module" });
			worker.onmessage = (e) => {
				if (signal.aborted) { return; }
				if (e.data) { show(e.data); } else { unavailable(); }
				worker?.terminate();
			};
			worker.onerror = unavailable;
			worker.postMessage(result);
		}
		read().catch(unavailable);
		return () => {
			controller.abort();
			worker?.terminate();
		};
	}, [records, tick]);
	return (
		<>
			{ error &&
				<div className="hb-row" role="alert">
					{ error }
					<Button
						tone="secondary"
						onClick={() => {
							fail("");
							count(0);
							retry(t => t + 1);
						}}
					>
						Réessayer
					</Button>
				</div> }
			{ !records.length && <p>La carte apparaîtra après votre premier trajet enregistré avec le club.</p> }
			{ records.length > 0 && !regions && !error &&
				<span role="status">
					Préparation de la carte · { progress } / { records.length }
				</span> }
			{ regions &&
				<div className="hb-stack">
					<AtlasFrame traces={traces} atlas={regions} />
					{ regions.charted < records.length &&
					<small>Exploration calculée sur { regions.charted } tracés disponibles sur { records.length }.</small> }
					<div className="hb-grid">
						{ Object.entries({
							Pays: regions.countries,
							Départements: regions.departments,
							Cols: regions.passes,
						}).map(([name, items]) =>
							<details key={name} className="hb-item">
								<summary>
									{ name } · { items.length }
								</summary>
								{ items.join(" · ") || "Aucune découverte" }
							</details>) }
					</div>
				</div> }
			<RiderBadges book={book} atlas={regions} />
		</>
	);
}

export default function Garage() {
	const { user } = useUser();
	const [tick, refresh] = useState(0);
	const {
		data, status,
	} = useApi<GarageBook>("/rider?garage=2", [tick, user?.id], { parseDates: false });
	const personal = usePersonalRecords(user?.id, tick);
	const {
		ask, dialog,
	} = useEventDecision();
	const {
		run, busy,
	} = useAction();
	const [mode, set] = useState<"garage" | "carnet" | "atlas">(() => new URLSearchParams(location.search).has("atlas") ? "atlas" : "garage");
	const [edit, select] = useState<number>();
	const [maintain, open] = useState<number>();
	const [filter, choose] = useState("");
	const [activity, selectActivity] = useState("");
	const [kind, filterKind] = useState<"all" | "club" | "private">("all");
	const [correction, changeRecord] = useState<RecordLine>();
	useEffect(() => {
		if (data && data.owner === user?.id) { setGarageName(data.owner, [...data.records, ...personal.records].some(r => activityOf(r.activity) !== "moto")); }
	}, [
		data,
		user?.id,
		personal.records,
	]);
	useEffect(() => changeRecord(undefined), [user?.id]);
	const retry = () => refresh(t => t + 1);
	if (!data || data.owner !== user?.id) {
		return <Feedback status={status} retry={retry} />;
	}
	const {
		bikes, companions,
	} = data;
	const records = [...data.records, ...personal.records].sort((a, b) => b.date - a.date);
	function change(body: object, url = "/rider?garage=2") {
		run(url, body, () => {
			select(undefined);
			changeRecord(undefined);
			retry();
			toast.success("Carnet mis à jour");
		});
	}
	const bike = bikes.find(b => b.id === edit);
	const available = bikes.filter(b => !b.archived);
	const outings = new Set(records.map(outing)).size;
	const atCapacity = available.length >= 12;
	const filtered = filterRecords(records, activity, filter, kind);
	const cycles = records.filter(r => activityOf(r.activity) !== "moto");
	const total = (list: RecordLine[]) => distance(list.reduce((n, r) => n + (r.meters ?? 0), 0));
	return (
		<div className="hb-stack hb-enter">
			{ dialog }
			{ correction && <RideCorrection
				record={correction} bikes={bikes} busy={busy} close={() => changeRecord(undefined)} save={(body) => {
					if (correction.personalId) {
						change({
							...body,
							owner: data.owner,
							revision: correction.revision,
						}, `/rider/personal/${correction.personalId}/correct`);
					} else {
						change({
							...body,
							action: "correct",
							journey: correction.id,
						});
					}
				}}
			/> }
			{ personal.status === 0 && <p role="status">Chargement des trajets privés…</p> }
			{ personal.status !== 0 && personal.status !== 200 && <div role="alert" className="hb-row">Les trajets privés manquent au bilan.<Button tone="secondary" onClick={retry}>Réessayer</Button></div> }
			<div className="ride-stats">
				<div>
					<strong>{ total(records.filter(r => activityOf(r.activity) === "moto")) }</strong>Distance à moto
				</div>
				{ cycles.length > 0 &&
					<div>
						<strong>{ total(cycles) }</strong>Distance à vélo
					</div> }
				<div>
					<strong>{ outings }</strong>{ outings > 1 ? "Balades" : "Balade" }
				</div>
				<div>
					<strong>{ companions }</strong>{ companions > 1 ? "Compagnons" : "Compagnon" }
				</div>
				<div>
					<strong>{ available.length }</strong>{ available.length > 1 ? "Motos" : "Moto" }
				</div>
			</div>
			<div className="hb-between">
				<Tabs
					current={mode}
					items={{
						garage: "Garage",
						carnet: "Carnet de route",
						atlas: "Carte et badges",
					}}
					onSelect={(v) => {
						set(v);
						open(undefined);
						select(undefined);
					}}
				/>
				{ mode === "atlas" &&
					<div className="hb-row">
						<Link className="ui-trigger px-4 py-3" to="/collections">Collections</Link>
						<Link className="ui-trigger px-4 py-3" to="/saison?vue=defis">Défis du club</Link>
					</div> }
				{ mode === "garage" && maintain == null && edit == null &&
					<div className="hb-row">
						<Link className="ui-trigger px-4 py-3" to="/saison?vue=composants">Vélos et composants</Link>
						<Link className="ui-trigger px-4 py-3" to="/saison?vue=consommation">Consommation</Link>
					</div> }
				{ mode === "garage" && atCapacity && <small>Limite de 12 motos atteinte. Archivez une moto pour libérer une place.</small> }
				{ mode === "garage" && edit == null && maintain == null && !atCapacity &&
					<Button
						onClick={() => {
							select(0);
							open(undefined);
						}}
					>
						<Plus size={16} />
						Ajouter une moto
					</Button> }
			</div>
			{ mode === "garage" &&
				<>
					{ edit != null &&
						<BikeEditor key={edit} bike={bike} busy={busy} close={() => select(undefined)} save={change} /> }
					{ edit == null && maintain == null &&
						<div className="grid gap-4 xl:grid-cols-2">
							{ cycleGroups(cycles).map(([name, rides]) =>
								<Card className="hb-stack" key={name}>
									<Bicycle size={40} className="text-teal"/>
									<h2>{ name }</h2>
									<strong>{ total(rides) } enregistrés</strong>
									<small>Équipement du dernier trajet · { rides[0].cycle?.electric ? "Assistance électrique" : "Vélo" }
										{ rides[0].cycle?.load != null && ` · Bagages ${rides[0].cycle?.load} kg` }
									</small>
									<Button
										tone="secondary" onClick={() => {
											selectActivity(activityOf(rides[0].activity));
											choose("");
											filterKind("all");
											set("carnet");
										}}
									>Carnet de route
									</Button>
								</Card>) }
							{ !bikes.length && !cycles.length &&
								<Card className="hb-list">
									<h2>À vélo ou à moto</h2>
									<p>Choisissez <strong>Vélos et composants</strong> pour enregistrer un vélo ou <strong>Ajouter une moto</strong>. Vos trajets à vélo apparaîtront aussi dans le garage dès le premier enregistrement.</p>
								</Card> }
							{ bikes.map(b =>
								<Card key={b.id} className="hb-stack">
									{ b.photo ?
										<Picture
											alt={title(b)}
											src={`data:image/jpeg;base64,${ b.photo}`}
											className="object-cover w-full h-48 rounded-2xl"
										/> :
										<Motorbike size={40} className="text-teal" /> }
									<div className="hb-between">
										<h2>{ title(b) }</h2>
										{ b.archived && <span className="hb-chip"><Archive/>Archivée</span> }
										{ b.active &&
											<span className="hb-chip">
												<Check />
												Moto active
											</span> }
									</div>
									<small>{ specifications(b) }</small>
									<strong>
										{ distance(records.reduce((s, r) => s + (activityOf(r.activity) === "moto" && r.bike === b.id ? r.meters ?? 0 : 0), 0)) }{ " " }
										enregistrés
									</strong>
									<div className="hb-row">
										<Button
											tone="secondary"
											onClick={() => open(b.id)}
										>
											<Wrench size={16}/>Entretien
										</Button>
										{ b.archived ?
											<Button
												tone="secondary"
												disabled={busy || atCapacity}
												onClick={() => change({
													action: "restore",
													bike: b.id,
												})}
											>
												<ArchiveRestore size={16}/>Restaurer
											</Button> :
											<>
												<Button
													tone="secondary"
													disabled={busy}
													onClick={() => change({
														action: "select",
														bike: b.active ? null : b.id,
													})}
												>
													{ b.active ? "Désactiver" : "Activer" }
												</Button>
												<Button
													tone="secondary"
													onClick={() => {
														select(b.id);
														open(undefined);
													}}
												>
													Modifier
												</Button>
												<Button
													tone="secondary"
													disabled={busy}
													onClick={async () => {
														if (await ask({
															title: `Archiver ${title(b)} ?`,
															description: "Ses trajets et son historique d’entretien seront conservés. Vous pourrez la restaurer à tout moment.",
															action: "Archiver",
														})) {
															open(undefined);
															change({
																action: "archive",
																bike: b.id,
															});
														}
													}}
												>
													<Archive size={16}/>Archiver
												</Button>
												<button
													className="text-red py-2"
													disabled={busy}
													onClick={async () => {
														if (
															await ask({
																title: "Supprimer cette moto ?",
																description: `${title(b)} · Son entretien et ses factures seront supprimés. Les trajets seront conservés sans cette moto.`,
																danger: true,
																action: "Supprimer",
															})
														) {
															open(undefined);
															change({
																action: "delete",
																bike: b.id,
															});
														}
													}}
												>
													Supprimer
												</button>
											</> }
									</div>
								</Card>) }
						</div> }
					{ maintain != null &&
						<div className="hb-stack">
							<Button className="justify-self-start" tone="secondary" onClick={() => open(undefined)}>
								<ArrowLeft size={16}/>Retour au garage
							</Button>
							<Maintenance key={maintain} bike={maintain} onChange={retry} />
						</div> }
				</> }
			{ mode === "carnet" &&
				<Card className="hb-stack">
					<div className="hb-row">
						<Link className="ui-trigger px-4 py-3" to="/saison">Ma saison</Link>
						<Link className="ui-trigger px-4 py-3" to="/saison?vue=activites">Importer une activité</Link>
						<Link className="ui-trigger px-4 py-3" to="/saison?vue=ascensions">Mes ascensions</Link>
					</div>
					<Tabs
						items={{
							all: "Tous",
							club: "Club",
							private: "Privés",
						}} current={kind} onSelect={filterKind}
					/>
					<Field name="Filtrer par pratique">
						<select
							value={activity} onChange={(e) => {
								selectActivity(e.currentTarget.value);
								choose("");
							}}
						>
							<option value="">Toutes les pratiques</option>
							{ Object.entries(practices).map(([v, name]) => <option key={v} value={v}>{ name }</option>) }
						</select>
					</Field>
					{ (!activity || activity === "moto") &&
						<Field name="Filtrer par moto">
							<select value={filter} onChange={e => choose(e.currentTarget.value)}>
								<option value="">Toutes les motos</option>
								<option value="0">Sans moto</option>
								{ bikes.map(b =>
									<option key={b.id} value={b.id}>
										{ title(b) }{ b.archived && " (archivée)" }
									</option>) }
							</select>
						</Field> }
					{ !filtered.length && <p>Aucun trajet pour cette sélection.</p> }
					{ filtered.map(r =>
						<div key={r.personalId ? `private-${r.personalId}` : r.id} className="hb-item">
							<div className="hb-between">
								<div className="hb-list">
									{ r.id > 0 ? <Link to={`/user-journey/${ r.id}`}>{ r.title || "Trajet personnel" }</Link> : <strong>{ r.title || "Trajet privé" }</strong> }
									<span className="hb-chip">{ practices[activityOf(r.activity)] }{ typeof r.cycle?.name === "string" && r.cycle.name && ` · ${r.cycle.name}` }</span>
									<small>
										{ dateLabel(r.date) } · { distance(r.meters ?? undefined) }
									</small>
									{ r.event && <Link to={`/events/${ r.event}`}>Ouvrir la sortie →</Link> }
									{ (r.personalId || r.id > 0) &&
										<Link to={`/saison?vue=activites&activite=${r.personalId ? `p:${r.personalId}` : `j:${r.id}`}`}>
											Mesures et export FIT →
										</Link> }
								</div>
								{ activityOf(r.activity) === "moto" && r.id > 0 &&
									<Field name="Moto du trajet">
										<select
											disabled={busy}
											value={r.bike ?? ""}
											onChange={e =>
												change({
													action: "assign",
													journey: r.id,
													bike: +e.currentTarget.value || null,
												})}
										>
											<option value="">Sans moto</option>
											{ bikes.map(b =>
												<option key={b.id} value={b.id}>
													{ title(b) }{ b.archived && " (archivée)" }
												</option>) }
										</select>
									</Field> }
								<Button tone="secondary" disabled={busy} onClick={() => changeRecord(r)}>Corriger l’activité</Button>
							</div>
						</div>) }
				</Card> }
			{ mode === "atlas" &&
				<Card className="hb-stack">
					<h2>Mes routes du club</h2>
					<small>Les zones et cols sont estimés localement à partir des tracés disponibles.</small>
					<AtlasMap key={`${data.owner}-${tick}`} book={data} />
				</Card> }
		</div>
	);
}
function BikeEditor({
	bike,
	busy,
	close,
	save,
}: {
	bike?: Bike;
	busy: boolean;
	close: () => void;
	save: (body: object) => void;
}) {
	const s = bike?.spec;
	const [reading, wait] = useState(false);
	const [image, photo] = useState<string>();
	return (
		<Card>
			<form
				className="hb-stack"
				onSubmit={(e) => {
					e.preventDefault();
					const f = new FormData(e.currentTarget);
					const text = (k: string) => String(f.get(k)).trim();
					save({
						action: "save",
						bike: bike?.id,
						photo: image,
						spec: {
							brand: text("brand"),
							model: text("model"),
							year: text("year") ? +text("year") : null,
							cc: text("cc") ? +text("cc") : null,
							tankDl: text("tank") ? Math.round(+text("tank") * 10) : null,
							consumptionDl: text("consumption") ? Math.round(+text("consumption") * 10) : null,
							fuel: text("fuel") || null,
						},
					});
				}}
			>
				<h2>{ bike ? "Modifier la moto" : "Nouvelle moto" }</h2>
				<div className="hb-grid">
					<Field name="Marque">
						<input name="brand" required maxLength={45} defaultValue={s?.brand} />
					</Field>
					<Field name="Modèle">
						<input name="model" required maxLength={65} defaultValue={s?.model} />
					</Field>
					<Field name="Année (facultative)">
						<input
							type="number"
							name="year"
							min={1885}
							max={new Date().getFullYear() + 1}
							defaultValue={s?.year ?? ""}
						/>
					</Field>
					<Field name="Cylindrée (cm³, facultative)">
						<input type="number" name="cc" min={1} max={10000} defaultValue={s?.cc ?? ""} />
					</Field>
					<Field name="Réservoir (L, facultatif)">
						<input
							type="number"
							name="tank"
							min={1}
							max={200}
							step=".1"
							defaultValue={s?.tankDl == null ? "" : s.tankDl / 10}
						/>
					</Field>
					<Field name="Consommation (L/100 km, facultative)">
						<input
							type="number"
							name="consumption"
							min={0.5}
							max={40}
							step=".1"
							defaultValue={s?.consumptionDl == null ? "" : s.consumptionDl / 10}
						/>
					</Field>
					<Field name="Carburant">
						<select name="fuel" defaultValue={s?.fuel ?? ""}>
							<option value="">Non renseigné</option>
							{ [
								"SP98",
								"E10",
								"SP95",
								"E85",
								"Gazole",
								"GPLc",
							].map(k =>
								<option key={k}>{ k }</option>) }
						</select>
					</Field>
					<Field name="Photo">
						<input
							type="file"
							accept="image/png,image/jpeg,image/webp"
							disabled={reading}
							onChange={async (e) => {
								const file = e.currentTarget.files?.[0];
								if (!file) {
									return;
								}
								wait(true);
								try {
									photo(await picture(file));
								} catch {
									toast.error("Image illisible ou trop grande.");
								} finally {
									wait(false);
								}
							}}
						/>
					</Field>
				</div>
				{ (image ?? bike?.photo) &&
					<div className="hb-row">
						<Picture
							alt="Aperçu"
							className="rounded-xl w-32"
							src={`data:image/jpeg;base64,${ image ?? bike?.photo}`}
						/>
						<button type="button" onClick={() => photo("")}>
							Retirer la photo
						</button>
					</div> }
				<div className="hb-row">
					<Button type="submit" loading={busy} disabled={reading}>
						Enregistrer
					</Button>
					<Button tone="secondary" type="button" onClick={close}>
						Annuler
					</Button>
				</div>
			</form>
		</Card>
	);
}

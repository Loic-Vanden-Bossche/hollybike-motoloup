import {
	useState, useEffect,
} from "preact/hooks";
import { Link } from "react-router-dom";
import {
	Bike as Motorcycle, Plus, Wrench, Check, Medal,
} from "lucide-preact";
import { toast } from "react-toastify";
import { Button } from "../components/Button/Button";
import { Card } from "../components/Card/Card";
import {
	useApi, api,
} from "../utils/useApi";
import { useEventDecision } from "../events/EventDecision";
import { useTheme } from "../theme/context";
import { useUser } from "../user/useUser";
import {
	Field, Feedback, Tabs, dateLabel, picture, useAction,
} from "./shared";
import {
	Screen, Point, themeOptions,
} from "./mapBridge";
import { Maintenance } from "./Maintenance";
import { distance } from "../journey/metrics";

type Bike = {
	id: number;
	active: boolean;
	photo?: string;
	spec: {
		brand: string;
		model: string;
		year: number;
		cc: number;
		tankDl: number;
		consumptionDl: number;
		fuel: string;
	};
};
type RecordLine = {
	id: number;
	event?: number;
	date: number;
	bike?: number;
	title?: string;
	meters?: number
};
type GarageBook = {
	owner: number;
	bikes: Bike[];
	records: RecordLine[];
	companions: number
};
const title = (b: Bike) => `${b.spec.brand } ${ b.spec.model}`;
type Atlas = {
	countries: string[];
	departments: string[];
	passes: string[]
};
function AtlasMap({ records }: { records: RecordLine[] }) {
	const { dark } = useTheme();
	const [tick, retry] = useState(0);
	const [lines, load] = useState<Point[][]>();
	const [regions, show] = useState<Atlas>();
	const [error, fail] = useState("");
	const [progress, count] = useState(0);
	useEffect(() => {
		if (!records.length) {
			return;
		}
		const controller = new AbortController();
		const worker = new Worker(new URL("./regions.worker.ts", import.meta.url), { type: "module" });
		worker.onmessage = (e) => {
			if (e.data) {
				show(e.data);
			} else {
				fail("Atlas indisponible.");
			}
		};
		worker.onerror = () => fail("Atlas indisponible.");
		const { signal } = controller;
		async function read() {
			const result: Point[][] = [];
			for (let i = 0; i < records.length; i += 16) {
				const ids = records.slice(i, i + 16).map(r => r.id);
				const r = await api<{ lines: Point[][] }[]>(`/rider/outlines?ids=${ ids.join(",")}`, { signal });
				if (signal.aborted) {
					return;
				}
				if (!r.data) {
					fail("Carte du carnet indisponible.");
					return;
				}
				for (const trace of r.data) {
					result.push(...trace.lines.filter(l => l.length > 1));
				}
				count(i + ids.length);
			}
			load(result);
			worker.postMessage(result);
		}
		read();
		return () => {
			controller.abort();
			worker.terminate();
		};
	}, [records, tick]);
	const n = new Set(records.map(r => r.event ?? -r.id)).size;
	const km = Math.floor(records.reduce((sum, r) => sum + (r.meters ?? 0), 0) / 1000);
	const anniversary = new Date(records[records.length - 1]?.date);
	anniversary.setFullYear(anniversary.getFullYear() + 1);
	return (
		<>
			{ error &&
				<div className="hb-row" role="alert">
					{ error }
					<Button
						onClick={() => {
							fail("");
							retry(t => t + 1);
						}}
					>
						Réessayer
					</Button>
				</div> }
			{ records.length > 0 && !lines && !error &&
				<span role="status">
					Préparation de la carte · { progress } / { records.length }
				</span> }
			{ lines && lines.length > 0 &&
				<iframe
					key={String(dark) + tick}
					src="/ride-tools/rider.html"
					title="Mes routes"
					className="hb-maps"
					style={{ height: "22rem" }}
					onLoad={(e) => {
						const frame = e.currentTarget.contentWindow as Screen;
						for (const l of lines) {
							frame.addRide(l);
						}
						frame.openRides(!dark, themeOptions(frame, !dark).reduced);
					}}
				/> }
			{ regions &&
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
				</div> }
			<div className="hb-grid">
				{ (
					[
						[
							"Premiers tours",
							n,
							1,
						],
						[
							"Au sommet",
							regions?.passes.length,
							1,
						],
						[
							"Curiosité locale",
							regions?.departments.length,
							3,
						],
						[
							"Sans frontières",
							regions?.countries.length,
							2,
						],
						[
							"Grand tourisme",
							km,
							1000,
						],
						[
							"Habitué du club",
							n,
							10,
						],
						[
							"Premier anniversaire",
							Number(+anniversary <= Date.now()),
							1,
						],
					] as const
				).map(([
					name,
					value,
					goal,
				]) =>
					<div key={name} className="hb-item" data-active={value != null && value >= goal}>
						<div className="hb-row">
							<Medal className={value != null && value >= goal ? "text-copper" : "text-subtext-0"} />
							<strong>{ name }</strong>
						</div>
						<small>
							{ value == null ? "En attente de l’atlas" : value >= goal ? "Débloqué" : `${value } / ${ goal}` }
						</small>
					</div>) }
			</div>
		</>
	);
}

export default function Garage() {
	const { user } = useUser();
	const [tick, refresh] = useState(0);
	const {
		data, status,
	} = useApi<GarageBook>("/rider", [tick]);
	const {
		ask, dialog,
	} = useEventDecision();
	const {
		run, busy,
	} = useAction();
	const [mode, set] = useState<"garage" | "carnet" | "atlas">("garage");
	const [edit, select] = useState<number>();
	const [maintain, open] = useState<number>();
	const [filter, choose] = useState("");
	const retry = () => refresh(t => t + 1);
	if (!data || data.owner !== user?.id) {
		return <Feedback status={status} retry={retry} />;
	}
	const {
		bikes, records, companions,
	} = data;
	function change(body: object) {
		run<GarageBook>("/rider", body, () => {
			select(undefined);
			retry();
			toast.success("Carnet mis à jour");
		});
	}
	const bike = bikes.find(b => b.id === edit);
	const filtered = filter ? records.filter(r => (r.bike ?? 0) === +filter) : records;
	return (
		<div className="hb-stack hb-enter">
			{ dialog }
			<div className="ride-stats">
				<div>
					<strong>{ distance(records.reduce((n, r) => n + (r.meters ?? 0), 0)) }</strong>Distance cumulée
				</div>
				<div>
					<strong>{ new Set(records.map(r => r.event ?? -r.id)).size }</strong>Balades
				</div>
				<div>
					<strong>{ companions }</strong>Compagnons
				</div>
				<div>
					<strong>{ bikes.length }</strong>Motos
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
				{ mode === "garage" && edit == null &&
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
					{ edit == null &&
						<div className="grid gap-4 xl:grid-cols-2">
							{ !bikes.length &&
								<Card>Ajoutez une première moto pour suivre son kilométrage et ses entretiens.</Card> }
							{ bikes.map(b =>
								<Card key={b.id} className="hb-stack">
									{ b.photo ?
										<img
											alt={title(b)}
											src={`data:image/jpeg;base64,${ b.photo}`}
											className="object-cover w-full h-48 rounded-2xl"
										/> :
										<Motorcycle size={40} className="text-teal" /> }
									<div className="hb-between">
										<h2>{ title(b) }</h2>
										{ b.active &&
											<span className="hb-chip">
												<Check />
												Moto active
											</span> }
									</div>
									<small>
										{ b.spec.year } · { b.spec.cc } cm³ · { b.spec.fuel } · { (b.spec.tankDl / 10).toLocaleString("fr-FR") } L ·{ " " }
										{ (b.spec.consumptionDl / 10).toLocaleString("fr-FR") } L/100 km
									</small>
									<strong>
										{ distance(records.reduce((s, r) => s + (r.bike === b.id ? r.meters ?? 0 : 0), 0)) }{ " " }
										enregistrés
									</strong>
									<div className="hb-row">
										<Button
											tone={maintain === b.id ? "primary" : "secondary"}
											onClick={() => open(maintain === b.id ? undefined : b.id)}
										>
											<Wrench size={16} />
											Entretien
										</Button>
										{ !b.active &&
											<Button
												tone="secondary"
												disabled={busy}
												onClick={() => change({
													action: "select",
													bike: b.id,
												})}
											>
												Activer
											</Button> }
										<Button
											tone="secondary"
											onClick={() => {
												select(b.id);
												open(undefined);
											}}
										>
											Modifier
										</Button>
										<button
											className="text-red py-2"
											disabled={busy}
											onClick={async () => {
												if (
													await ask({
														title: "Supprimer cette moto ?",
														description:
															`${title(b)
															} · Son entretien et ses factures seront supprimés. Les trajets seront conservés sans cette moto.`,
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
									</div>
								</Card>) }
						</div> }
					{ maintain != null && <Maintenance key={maintain} bike={maintain} /> }
				</> }
			{ mode === "carnet" &&
				<Card className="hb-stack">
					<Field name="Filtrer par moto">
						<select value={filter} onChange={e => choose(e.currentTarget.value)}>
							<option value="">Toutes les motos</option>
							<option value="0">Sans moto</option>
							{ bikes.map(b =>
								<option key={b.id} value={b.id}>
									{ title(b) }
								</option>) }
						</select>
					</Field>
					{ !filtered.length && <p>Aucun trajet pour cette sélection.</p> }
					{ filtered.map(r =>
						<div key={r.id} className="hb-item">
							<div className="hb-between">
								<div className="hb-list">
									<Link to={`/user-journey/${ r.id}`}>{ r.title || "Trajet personnel" }</Link>
									<small>
										{ dateLabel(r.date) } · { distance(r.meters) }
									</small>
									{ r.event && <Link to={`/events/${ r.event}`}>Ouvrir la sortie →</Link> }
								</div>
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
												{ title(b) }
											</option>) }
									</select>
								</Field>
							</div>
						</div>) }
				</Card> }
			{ mode === "atlas" &&
				<Card className="hb-stack">
					<h2>Mes routes</h2>
					<small>Les zones et cols sont estimés localement à partir des tracés disponibles.</small>
					<AtlasMap records={records} />
					<div className="hb-item" data-active={companions >= 5}>
						En bonne compagnie · { companions >= 5 ? "Débloqué" : `${companions } / 5 compagnons` }
					</div>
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
							year: +text("year"),
							cc: +text("cc"),
							tankDl: Math.round(+text("tank") * 10),
							consumptionDl: Math.round(+text("consumption") * 10),
							fuel: text("fuel"),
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
					<Field name="Année">
						<input
							type="number"
							name="year"
							required
							min={1885}
							max={new Date().getFullYear() + 1}
							defaultValue={s?.year}
						/>
					</Field>
					<Field name="Cylindrée (cm³)">
						<input type="number" name="cc" min={1} max={10000} required defaultValue={s?.cc} />
					</Field>
					<Field name="Réservoir (L)">
						<input
							type="number"
							name="tank"
							min={1}
							max={200}
							step=".1"
							required
							defaultValue={s ? s.tankDl / 10 : undefined}
						/>
					</Field>
					<Field name="Consommation (L/100 km)">
						<input
							type="number"
							name="consumption"
							min={0.5}
							max={40}
							step=".1"
							required
							defaultValue={s ? s.consumptionDl / 10 : undefined}
						/>
					</Field>
					<Field name="Carburant">
						<select name="fuel" defaultValue={s?.fuel}>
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
						<img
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

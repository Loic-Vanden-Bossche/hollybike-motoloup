import { useState } from "preact/hooks";
import {
	Link, useSearchParams,
} from "react-router-dom";
import {
	Plus, Wrench, Archive, ArrowRightLeft,
} from "lucide-preact";
import { toast } from "react-toastify";
import { Button } from "../components/Button/Button";
import { Card } from "../components/Card/Card";
import {
	Field, dateLabel,
} from "../club/shared";
import {
	type Activity, practices,
} from "../club/activities";
import {
	localMinute, instant, euros, cents,
} from "../events/eventValues";
import {
	type Personal, type Bike, type Part, parts, duration, length,
} from "./model";
import {
	Bar, Practice,
} from "./Fields";
import { Energy } from "./Energy";

type Material = Personal & { bike: Bike };
const today = () => localMinute(new Date());

export function MountSelect({
	bikes,
	current,
	choose,
	name = "Monture",
}: {
	bikes: Bike[];
	current: string;
	choose: (key: string) => void;
	name?: string;
}) {
	return (
		<Field name={name}>
			<select required value={current} onChange={e => choose(e.currentTarget.value)}>
				{ bikes.map(b =>
					<option key={b.key} value={b.key}>
						{ b.name } · { practices[b.activity] }
						{ b.electric && " · VAE" }
					</option>) }
			</select>
		</Field>
	);
}

function CycleForm({
	view,
	send,
	busy,
	initial,
	energy,
	close,
}: {
	initial?: Bike;
	energy: boolean;
	close: (key?: string) => void;
} & Personal) {
	const [activity, choose] = useState<Activity>(initial?.activity ?? "road");
	const [electric, toggle] = useState(initial?.electric ?? energy);
	return (
		<Card className="hb-stack">
			<h2>{ initial ? "Profil du vélo" : "Ajouter un vélo" }</h2>
			<form
				className="hb-stack"
				onSubmit={async (e) => {
					e.preventDefault();
					const f = new FormData(e.currentTarget);
					const name = String(f.get("name")).trim();
					const key = `c:${activity}:${name}`;
					if (!name || !initial && view.bikes.some(b => b.key === key)) {
						toast.error("Choisissez un nom de vélo distinct.");
						return;
					}
					const bike = {
						key,
						name,
						activity,
						electric,
						capacity: electric && f.get("capacity") ? Number(f.get("capacity")) : null,
						estimate: electric && f.get("estimate") ? Number(f.get("estimate")) : null,
					};
					if (
						await send({
							action: "bike",
							bike,
						})
					) {
						close(key);
					}
				}}
			>
				<div className="hb-grid">
					<Field name="Nom du vélo">
						<input name="name" required maxLength={60} readOnly={!!initial} defaultValue={initial?.name} />
					</Field>
					<Practice activity={activity} change={choose} disabled={!!initial} />
				</div>
				<small>Reprenez la pratique et le nom du vélo utilisés sur le téléphone pour retrouver ses sorties.</small>
				{ energy ?
					<small>La consommation concerne les vélos à assistance électrique. Pour un vélo sans assistance, ouvrez <Link to="/saison?vue=composants">Composants</Link>.</small> :
					<label className="hb-row">
						<input type="checkbox" checked={electric} onChange={e => toggle(e.currentTarget.checked)} />
						Assistance électrique
					</label> }
				{ electric &&
					<div className="hb-grid">
						<Field name="Capacité de la batterie (Wh)">
							<input name="capacity" type="number" step="0.01" min={1} max={5000} defaultValue={initial?.capacity ?? ""} />
						</Field>
						<Field name="Consommation estimée (Wh/km)">
							<input
								name="estimate"
								type="number"
								step="0.01"
								min={0.01}
								max={500}
								defaultValue={initial?.estimate != null ? Number(initial.estimate.toFixed(2)) : ""}
							/>
						</Field>
					</div> }
				<div className="hb-row">
					<Button type="submit" disabled={busy}>
						Enregistrer le vélo
					</Button>
					<Button tone="secondary" type="button" onClick={() => close()}>
						Annuler
					</Button>
				</div>
			</form>
		</Card>
	);
}

function AddPart({
	bike, send, busy, close,
}: Material & { close: () => void }) {
	return (
		<Card className="hb-stack">
			<h2>Installer une pièce · { bike.name }</h2>
			<form
				className="hb-stack"
				onSubmit={async (e) => {
					e.preventDefault();
					const f = new FormData(e.currentTarget);
					const at = instant(String(f.get("at")))?.getTime();
					const name = String(f.get("name")).trim();
					if (!name || !at) {
						toast.error("Vérifiez le nom et la date de pose.");
						return;
					}
					if (
						await send({
							action: "part",
							name,
							kind: f.get("kind"),
							bike: bike.key,
							at,
							limitMeters: f.get("km") ? Math.round(Number(f.get("km")) * 1000) : null,
							limitHours: f.get("hours") ? Number(f.get("hours")) : null,
						})
					) {
						close();
					}
				}}
			>
				<div className="hb-grid">
					<Field name="Composant">
						<select name="kind">
							{ Object.entries(parts).map(([k, label]) =>
								<option key={k} value={k}>
									{ label }
								</option>) }
						</select>
					</Field>
					<Field name="Nom ou référence">
						<input name="name" maxLength={100} required />
					</Field>
					<Field name="Date de pose">
						<input name="at" type="datetime-local" required defaultValue={today()} />
					</Field>
				</div>
				<p className="hb-sub">Échéances facultatives depuis la première pose, toutes montures confondues.</p>
				<div className="hb-grid">
					<Field name="Échéance en kilomètres">
						<input name="km" type="number" min={0.001} max={2000000} step="0.001" />
					</Field>
					<Field name="Échéance en heures">
						<input name="hours" type="number" min={1} max={1000000} />
					</Field>
				</div>
				<div className="hb-row">
					<Button type="submit" disabled={busy}>
						Enregistrer la pièce
					</Button>
					<Button type="button" tone="secondary" onClick={close}>
						Annuler
					</Button>
				</div>
			</form>
		</Card>
	);
}

function PartCard({
	view, part, bike, send, busy,
}: Material & { part: Part }) {
	const [action, edit] = useState<"move" | "retire" | "service">();
	const others = view.bikes.filter(b => b.key !== bike.key);
	const [key, choose] = useState(others[0]?.key);
	const target = others.find(b => b.key === key);
	const [when, date] = useState(today);
	const name = (key: string) => view.bikes.find(b => b.key === key)?.name ?? "Ancienne monture";
	const thresholds = [
		{
			value: part.meters,
			limit: part.limitMeters,
			format: length,
		},
		{
			value: part.seconds,
			limit: part.limitHours ? part.limitHours * 3600 : null,
			format: duration,
		},
	];
	return (
		<Card className="hb-stack">
			<div className="hb-between">
				<h3>{ part.name }</h3>
				<span className="hb-chip">{ part.retired ? "Archivée" : parts[part.kind] }</span>
			</div>
			<div className="hb-list">
				<span>
					{ name(part.bike) } · { dateLabel(part.since, false) }
				</span>
				<strong className="sport-metric">
					{ length(part.meters) } · { duration(part.seconds) }
				</strong>
				{ thresholds.map(({
					value, limit, format,
				}, i) =>
					limit ?
						<div className="hb-list" key={i}>
							<Bar done={value} target={limit} label="Usage de la pièce" />
							<small>
								{ value >= limit ? "Échéance atteinte" : `Encore ${format(limit - value)}` } · Seuil de { format(limit) }
							</small>
						</div> :
						null) }
				{ !part.limitHours && !part.limitMeters && <small>Échéance non renseignée</small> }
			</div>
			<details className="hb-item">
				<summary>Historique · { part.services.length } intervention{ part.services.length > 1 ? "s" : "" }</summary>
				<div className="hb-list mt-3">
					{ part.moves.map(m =>
						<p key={m.at}>
							{ dateLabel(m.at) } · Pose sur { name(m.bike) }
						</p>) }
					{ part.services.map((s, i) =>
						<div className="hb-item" key={i}>
							<strong>{ s.text }</strong>
							<small>
								{ dateLabel(s.at) } { s.cost != null && ` · ${euros(s.cost)}` }
							</small>
							{ s.invoice && <p>Référence de facture · { s.invoice }</p> }
						</div>) }
				</div>
			</details>
			{ !part.retired && !action &&
				<div className="hb-row">
					<Button tone="secondary" onClick={() => edit("service")}>
						<Wrench size={16} />
						Ajouter une intervention
					</Button>
					<Button tone="secondary" disabled={!others.length} onClick={() => edit("move")}>
						<ArrowRightLeft size={16} />
						Transférer cette pièce
					</Button>
					<Button tone="secondary" onClick={() => edit("retire")}>
						<Archive size={16} />
						Archiver
					</Button>
					{ !others.length && <small>Ajoutez une seconde monture pour transférer cette pièce.</small> }
				</div> }
			{ action && !part.retired &&
				<form
					className="hb-item"
					onSubmit={async (e) => {
						e.preventDefault();
						const at = instant(when)?.getTime();
						if (at == null || action !== "service" && at <= part.since || at < part.moves[0].at) {
							toast.error("Vérifiez la date par rapport à la pose de la pièce.");
							return;
						}
						const f = new FormData(e.currentTarget);
						const details =
							action === "move" ?
								{
									from: part.bike,
									bike: target?.key,
								} :
								action === "service" ?
									{
										text: String(f.get("text")).trim(),
										invoice: String(f.get("invoice")).trim() || null,
										cost: f.get("cost") ? cents(String(f.get("cost"))) : null,
									} :
									{};
						if (
							await send({
								action,
								id: part.id,
								at,
								...details,
							})
						) {
							edit(undefined);
							toast.success(action === "move" ? `Pièce transférée vers ${target?.name}.` : "Historique mis à jour.");
						}
					}}
				>
					<h3>
						{{
							move: "Transférer cette pièce",
							retire: "Archiver la pièce",
							service: "Ajouter une intervention",
						}[action]}
					</h3>
					<Field name="Date et heure">
						<input type="datetime-local" value={when} required onInput={e => date(e.currentTarget.value)} />
					</Field>
					{ action === "move" &&
						<>
							<MountSelect bikes={others} current={key} choose={choose} name="Destination" />
							<strong>
								{ bike.name } → { target?.name }
							</strong>
							<p>
								Les sorties de { bike.name } avant cette date restent comptées. À partir du transfert, seules les sorties de{ " " }
								{ target?.name } s’ajoutent. Les interventions et références de facture suivent la pièce.
							</p>
						</> }
					{ action === "service" &&
						<>
							<Field name="Intervention">
								<textarea required name="text" maxLength={600} />
							</Field>
							<Field name="Coût (€)">
								<input name="cost" type="number" step="0.01" min={0} max={1000000} />
							</Field>
							<Field name="Référence de facture privée">
								<input name="invoice" maxLength={120} />
							</Field>
						</> }
					{ action === "retire" &&
						<p>
							Le cumul s’arrête à cette date. La pièce ne pourra plus être réinstallée. Son historique restera accessible.
						</p> }
					<div className="hb-row">
						<Button type="submit" disabled={busy} tone={action === "retire" ? "danger" : "primary"}>
							{{
								move: "Confirmer le transfert",
								service: "Enregistrer l’intervention",
								retire: "Confirmer l’archivage",
							}[action]}
						</Button>
						<Button type="button" tone="secondary" onClick={() => edit(undefined)}>
							Annuler
						</Button>
					</div>
				</form> }
		</Card>
	);
}
function Equipment({
	bike, view, send, busy,
}: Material) {
	const [open, show] = useState(false);
	const components = view.components.filter(c => c.bike === bike.key);
	const archived = components.filter(c => c.retired);
	const active = components.filter(c => !c.retired);
	return (
		<>
			<div className="hb-between">
				<h2>Composants de { bike.name }</h2>
				{ !open &&
					<Button onClick={() => show(true)}>
						<Plus size={16} />
						Ajouter une pièce
					</Button> }
			</div>
			{ open && <AddPart view={view} bike={bike} send={send} busy={busy} close={() => show(false)} /> }
			{ !active.length && !open &&
				<Card>
					Aucune pièce installée sur cette monture. Renseignez la date de pose pour inclure les sorties déjà enregistrées.
				</Card> }
			<div className="sport-split">
				{ active.map(part =>
					<PartCard key={part.id} view={view} bike={bike} part={part} send={send} busy={busy} />) }
			</div>
			{ !!archived.length &&
				<details className="hb-item">
					<summary>Pièces archivées · { archived.length }</summary>
					<div className="sport-split mt-3">
						{ archived.map(part =>
							<PartCard key={part.id} view={view} bike={bike} part={part} send={send} busy={busy} />) }
					</div>
				</details> }
		</>
	);
}
export function Garage({
	energy, ...props
}: Personal & { energy: boolean }) {
	const [params] = useSearchParams();
	const [chosen, select] = useState(`m:${params.get("moto")}`);
	const [form, set] = useState<"add" | "edit">();
	const available = props.view.bikes.filter(b => !energy || b.electric || b.activity === "moto");
	const bike = available.find(b => b.key === chosen) ?? available[0];
	return (
		<>
			<Card className="hb-stack">
				<div className="hb-between">
					<h2>{ energy ? "Consommation et autonomie" : "Carnet d’entretien" }</h2>
					<div className="hb-row">
						{ !form && bike && bike.activity !== "moto" &&
							<Button tone="secondary" onClick={() => set("edit")}>
								Profil du vélo
							</Button> }
						{ !form &&
							<Button tone="secondary" onClick={() => set("add")}>
								<Plus size={15} />
								Ajouter un vélo
							</Button> }
					</div>
				</div>
				{ bike ?
					<MountSelect
						current={bike.key}
						bikes={available}
						choose={(key) => {
							select(key);
							set(undefined);
						}}
					/> :
					<p>
						{ energy ?
							"Ajoutez une moto dans le garage ou activez l’assistance électrique dans le profil du vélo sous Composants." :
							"Ajoutez un vélo ou une moto pour suivre son équipement." }{ " " }
						<Link className="text-teal" to="/garage">
							Ouvrir le garage →
						</Link>
					</p> }
			</Card>
			{ form ?
				<CycleForm
					{...props}
					energy={energy}
					initial={form === "edit" ? bike : undefined}
					close={(key) => {
						if (key) {
							select(key);
						}
						set(undefined);
					}}
				/> :
				bike &&
				(energy ? <Energy key={bike.key} {...props} bike={bike} /> : <Equipment key={bike.key} {...props} bike={bike} />) }
		</>
	);
}

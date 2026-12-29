import { useState } from "preact/hooks";
import {
	Copy, LockKeyhole,
} from "lucide-preact";
import { toast } from "react-toastify";
import { usePanel } from "../portal/usePanel";
import { Button } from "../components/Button/Button";
import {
	Field, Feedback, dateLabel,
} from "../club/shared";
import {
	localMinute, instant,
} from "../events/eventValues";
import { useEventDecision } from "../events/EventDecision";
import { Arrival } from "./Arrival";
import {
	civil, epoch, type AlertLink, type Context, type AlertInfo,
} from "./model";

type Links = {
	links: AlertLink[];
	token?: string
};
export function Family({ ctx }: { ctx: Context }) {
	const {
		day, view, slots,
	} = ctx;
	const panel = usePanel<Links>(`/events/${view.event}/voyage/family`);
	const [target, choose] = useState<AlertLink | null>();
	const [preview, show] = useState<AlertInfo & { service?: number }>();
	const [share, position] = useState(false);
	const [issued, set] = useState<{
		id: number;
		url: string
	}>();
	const [slot, select] = useState<number>();
	const {
		ask, dialog,
	} = useEventDecision();
	if (!panel.data) { return <Feedback status={panel.status} retry={panel.refresh} />; }
	const leg = slots.find(s => s.id === slot);
	const offset = target?.offset ?? leg?.endOffset ?? day.endOffset;
	const now = Date.now();
	function edit(row?: AlertLink) {
		select(row?.service ?? undefined);
		position(false);
		show(undefined);
		choose(row ?? null);
	}
	const links = panel.data.links.filter(l => l.day === day.id && l.expires > now);
	return (
		<div className="hb-stack">
			{ dialog }
			<div className="hb-between">
				<h2 className="hb-row">
					<LockKeyhole size={20} />
					Prévenir un proche
				</h2>
				<Button tone="secondary" disabled={panel.busy} onClick={panel.refresh}>
					Actualiser mes liens
				</Button>
			</div>
			<p>
				Votre proche verra le titre de l’étape, l’arrivée estimée et vos nouvelles. Chaque lien peut être transmis
				à d’autres personnes. Il ne contient ni liste des voyageurs ni réservation personnelle.
			</p>
			{ target === undefined ?
				<Button className="justify-self-start" onClick={() => edit()}>
					Préparer un lien
				</Button> :
				<form
					className="hb-item"
					key={target?.id ?? 0}
					onInput={() => show(undefined)}
					onSubmit={(e) => {
						e.preventDefault();
						const f = new FormData(e.currentTarget);
						const eta = epoch(String(f.get("eta")), offset);
						const expires = target?.expires ?? instant(String(f.get("expires")))?.getTime();
						const at = Date.now();
						if (!Number.isFinite(eta) || !expires || eta <= at || expires <= eta || expires > at + 30 * 86400000) { return toast.warn("Choisissez une arrivée à venir et une expiration ultérieure dans les 30 jours."); }
						const lat = share ? Number(f.get("lat")) : undefined,
							lon = share ? Number(f.get("lon")) : undefined;
						show({
							title: target?.title ?? leg?.name ?? day.title,
							service: slot,
							eta,
							expires,
							offset,
							lat,
							lon,
							updated: at,
						});
					}}
				>
					<div className="hb-grid">
						{ !target &&
							<Field name="Étape à partager">
								<select
									value={slot ?? ""}
									onChange={(e) => {
										select(+e.currentTarget.value || undefined);
										show(undefined);
									}}
								>
									<option value="">Journée · { day.title }</option>
									{ slots.map(s =>
										<option key={s.id} value={s.id}>
											{ s.name }
										</option>) }
								</select>
							</Field> }
						<Field name="Arrivée estimée (heure à destination)">
							<input
								key={slot}
								type="datetime-local"
								required
								name="eta"
								defaultValue={civil(target?.eta ?? leg?.end ?? day.finish, offset)}
							/>
						</Field>
						{ !target &&
							<Field name="Expiration (heure de cet appareil)">
								<input
									type="datetime-local"
									required
									name="expires"
									max={localMinute(new Date(now + 30 * 86400000))}
									defaultValue={localMinute(new Date(Math.min(now + 30 * 86400000, Math.max(now + 86400000, day.finish + 3600000))))}
								/>
							</Field> }
					</div>
					<label>
						<input
							type="checkbox"
							checked={share}
							onChange={() => {
								position(!share);
								show(undefined);
							}}
						/>
						Joindre une position saisie à la main
					</label>
					{ share ?
						<div className="hb-grid">
							<Field name="Latitude">
								<input type="number" step="any" name="lat" min="-90" max="90" required />
							</Field>
							<Field name="Longitude">
								<input type="number" step="any" name="lon" min="-180" max="180" required />
							</Field>
						</div> :
						<small>Aucune position. Une mise à jour retire la précédente.</small> }
					<div className="hb-row">
						<Button tone="secondary" type="submit">
							Voir comme mon proche
						</Button>
						<Button
							tone="secondary"
							type="button"
							onClick={() => {
								choose(undefined);
								show(undefined);
							}}
						>
							Annuler
						</Button>
					</div>
					{ preview &&
						<>
							<Arrival info={preview} now={Date.now()} />
							<Button
								type="button"
								loading={panel.busy}
								onClick={async () => {
									const {
										eta, lat, lon, expires, service,
									} = preview;
									const result = await panel.send(target ?
										{
											action: "update",
											id: target.id,
											eta,
											lat,
											lon,
										} :
										{
											action: "create",
											day: day.id,
											service,
											eta,
											expires,
											lat,
											lon,
										});
									if (!result) { return; }
									if (result.token) {
										const link = result.links.find(l => !panel.data?.links.some(s => s.id === l.id));
										if (link) {
											set({
												id: link.id,
												url: `${location.origin}/proche#${result.token}`,
											});
										}
									}
									show(undefined);
									choose(undefined);
								}}
							>
								{ target ? "Publier la mise à jour" : "Créer le lien" }
							</Button>
						</> }
				</form> }
			{ links.map(link =>
				<section className="hb-item" key={link.id}>
					<div className="hb-between">
						<strong>{ link.title }</strong>
						<span className="hb-chip">
							{ link.arrived ? "Arrivée confirmée" : "Lien actif" } · { dateLabel(link.expires) }
						</span>
					</div>
					{ issued?.id === link.id &&
						<>
							<Field name="Copiez ce lien maintenant, il ne sera plus affiché à la prochaine ouverture.">
								<input readOnly value={issued.url} onFocus={e => e.currentTarget.select()} />
							</Field>
							<Button
								className="justify-self-start"
								onClick={async () => {
									try {
										await navigator.clipboard.writeText(issued.url);
										toast.success("Lien copié.");
									} catch {
										toast.warn("Sélectionnez le lien pour le copier.");
									}
								}}
							>
								<Copy size={16} />
								Copier le lien
							</Button>
						</> }
					<details>
						<summary>Voir comme mon proche</summary>
						<Arrival info={link} now={now} />
					</details>
					<div className="hb-row">
						{ !link.arrived &&
							<>
								<Button tone="secondary" disabled={panel.busy} onClick={() => edit(link)}>
									Mettre à jour
								</Button>
								<Button
									disabled={panel.busy}
									onClick={async () => {
										if (
											await ask({
												title: "Confirmer mon arrivée ?",
												description: "Votre position sera retirée et l’heure de confirmation deviendra visible.",
												action: "Confirmer mon arrivée",
											})
										) {
											await panel.send({
												action: "arrive",
												id: link.id,
											});
										}
									}}
								>
									Confirmer mon arrivée
								</Button>
							</> }
						<Button
							tone="danger"
							disabled={panel.busy}
							onClick={async () => {
								if (
									await ask({
										title: "Révoquer le lien ?",
										description: "Votre proche ne verra plus les informations partagées.",
										action: "Révoquer le lien",
										danger: true,
									})
								) {
									if (await panel.send({
										action: "revoke",
										id: link.id,
									})) {
										if (target?.id === link.id) { choose(undefined); }
										if (issued?.id === link.id) { set(undefined); }
									}
								}
							}}
						>
							Révoquer le lien
						</Button>
					</div>
				</section>) }
		</div>
	);
}

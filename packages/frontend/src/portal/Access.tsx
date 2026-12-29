import { useState } from "preact/hooks";
import { QRCodeSVG } from "qrcode.react";
import { Link } from "react-router-dom";
import {
	Building2, Copy, Ticket, QrCode,
} from "lucide-preact";
import { toast } from "react-toastify";
import { Button } from "../components/Button/Button";
import { Card } from "../components/Card/Card";
import {
	dateLabel, Feedback, Field,
} from "../club/shared";
import {
	Activity, practices,
} from "../club/activities";
import type { TEvent } from "../types/TEvent";
import { EEventStatus } from "../types/EEventStatus";
import { useEventDecision } from "../events/EventDecision";
import { usePanel } from "./usePanel";
import { countLabel } from "./model";

type Quota = {
	id: number;
	club: number;
	name: string;
	step: number | null;
	route: string;
	referent: string;
	places: number;
	confirmed: number;
	joined: boolean;
};
type Meeting = {
	event: number;
	club: string;
	name: string;
	start: number;
	end: number;
	activity: Activity;
	program: string;
	quotas: Quota[];
};
function quotaLabel(q: Quota) {
	return [
		countLabel(q.places, "attribuée"),
		countLabel(q.confirmed, "confirmée"),
		countLabel(q.places - q.confirmed, "restante"),
	].join(" · ");
}

const labels = {
	pending: "En attente",
	accepted: "Place confirmée",
	refused: "Demande refusée",
	revoked: "Pass révoqué",
	linked: "Profil rattaché",
};
type Access = {
	link?: string;
	rules: string;
	remaining?: number;
	admin: boolean;
	requests: {
		id: number;
		name: string;
		email: string;
		state: keyof typeof labels;
		attended: boolean;
		feedback?: string;
		contact: boolean;
		membership: "none" | "requested" | "approved" | "refused" | "linked";
	}[];
	steps: {
		id: number;
		name: string
	}[];
	clubs: {
		id: number;
		name: string
	}[];
	quotas: Quota[];
	metrics: {
		opened: number;
		first: number;
		second: number
	};
};
type Update = (body: object) => Promise<Access | undefined>;

export function EventAccess({
	event, reload,
}: {
	event: TEvent;
	reload: () => void
}) {
	const [open, show] = useState(false);
	const {
		data, busy, status, refresh, send,
	} = usePanel<Access>(`/events/${event.id}/access`, open);
	const {
		ask, dialog,
	} = useEventDecision();
	const url = data?.link ? `${location.origin}/discovery#discovery=${encodeURIComponent(data.link)}` : "";
	const planned = event.status === EEventStatus.Scheduled && +event.start_date_time > Date.now();
	const change: Update = async (body) => {
		const latest = await send(body);
		if (latest) {
			reload();
			toast.success("Accès mis à jour");
		}
		return latest;
	};
	async function decide(action: string, request: number, description?: string) {
		if (
			!description ||
			await ask({
				title: "Confirmer cette décision ?",
				description,
				action: "Confirmer",
				danger: true,
			})
		) {
			await change({
				action,
				request,
			});
		}
	}
	return (
		<details
			className="hb-stack rounded-2xl border border-surface-2 p-4 mb-4"
			onToggle={e => show(e.currentTarget.open)}
		>
			<summary>Demandes · Pass découverte et clubs invités</summary>
			{ dialog }
			{ open &&
				(!data ?
					<Feedback status={status} retry={refresh} /> :
					<div className="hb-stack">
						<div className="hb-between">
							<span className="hb-chip">
								<Ticket />
								{ data.remaining == null ? "Sans limite" : countLabel(data.remaining, "place restante", "places restantes") }
							</span>
							<Button tone="secondary" disabled={busy} onClick={refresh}>
								Actualiser
							</Button>
						</div>
						{ planned &&
							<details>
								<summary>Inviter à découvrir la sortie</summary>
								<form
									className="hb-list"
									onSubmit={async (e) => {
										e.preventDefault();
										const rules = String(new FormData(e.currentTarget).get("rules")).trim();
										if (
											!url ||
											await ask({
												title: "Remplacer le lien ?",
												description: "L’ancien lien ne recevra plus de nouvelles demandes.",
												action: "Renouveler",
											})
										) {
											await change({
												action: "open",
												rules,
											});
										}
									}}
								>
									<Field name="Règles de la sortie">
										<textarea rows={3} name="rules" defaultValue={data.rules} required maxLength={500} />
									</Field>
									<Button type="submit" loading={busy}>
										{ url ? "Renouveler le lien" : "Créer le lien découverte" }
									</Button>
									{ url &&
										<>
											<Field name="Lien à partager">
												<input readOnly value={url} onFocus={e => e.currentTarget.select()} />
											</Field>
											<div className="hb-row">
												<Button
													type="button"
													tone="secondary"
													onClick={async () => {
														try {
															await navigator.clipboard.writeText(url);
															toast.success("Lien copié");
														} catch {
															toast.info("Sélectionnez le lien pour le copier.");
														}
													}}
												>
													<Copy size={16} />
													Copier le lien
												</Button>
												<Button
													type="button"
													tone="danger"
													disabled={busy}
													onClick={async () => {
														if (
															await ask({
																title: "Fermer les demandes ?",
																description: "Les pass existants restent valides.",
																action: "Fermer",
																danger: true,
															})
														) {
															await change({ action: "close" });
														}
													}}
												>
													Fermer les demandes
												</Button>
											</div>
											<details>
												<summary>
													<QrCode className="inline" size={18} /> Afficher le code QR
												</summary>
												<QRCodeSVG className="max-w-full" value={url} marginSize={4} size={186} />
											</details>
										</> }
								</form>
								{ data.admin &&
									<Link className="block my-3" to={`/associations/${event.association.id}/invitations?event=${event.id}`}>
										Partager une invitation d’adhésion pour cette sortie
									</Link> }
							</details> }
						<h3>Demandes · { data.requests.filter(r => r.state === "pending").length } en attente</h3>
						{ data.requests.map(r =>
							<div key={r.id} className="hb-item">
								<div className="hb-between">
									<strong>{ r.name }</strong>
									<span className="hb-chip">{ labels[r.state] }</span>
								</div>
								<small>{ r.email }</small>
								<div className="hb-row">
									{ r.state === "pending" && planned &&
										<>
											<Button disabled={busy || data.remaining === 0} onClick={() => decide("accept", r.id)}>
												Approuver
											</Button>
											<Button
												tone="danger"
												disabled={busy}
												onClick={() => decide("refuse", r.id, "La demande sera refusée.")}
											>
												Refuser
											</Button>
										</> }
									{ r.state === "accepted" &&
										<>
											{ !r.attended && +event.start_date_time <= Date.now() &&
												<Button disabled={busy} onClick={() => decide("attend", r.id)}>
													Pointer la présence
												</Button> }
											<Button
												tone="danger"
												disabled={busy}
												onClick={() => decide("revoke", r.id, "La place sera libérée et le pass perdra son accès.")}
											>
												Révoquer
											</Button>
										</> }
									{ r.attended && <span className="hb-chip">Présence reçue</span> }
								</div>
								{ r.feedback && <p>Retour privé · { r.feedback }</p> }
								{ r.feedback && <small>{ r.contact ? "Contact ultérieur accepté" : "Ne pas recontacter" }</small> }
								{ r.membership === "requested" &&
									<>
										<strong>Demande d’adhésion</strong>
										{ data.admin ?
											<>
												<small>
													Après accord, l’invité revient sur son pass et s’identifie avec la même adresse pour rattacher
													sa participation à son profil.
												</small>
												<div className="hb-row">
													<Button disabled={busy} onClick={() => decide("approveMembership", r.id)}>
														Accepter l’adhésion
													</Button>
													<Button
														tone="danger"
														disabled={busy}
														onClick={() =>
															decide("denyMembership", r.id, "L’invité ne pourra pas adhérer depuis ce pass.")}
													>
														Refuser l’adhésion
													</Button>
												</div>
											</> :
											<small>Décision du bureau attendue</small> }
									</> }
								{ r.membership === "approved" &&
									<small>Accord donné. L’invité doit rattacher son profil depuis son pass.</small> }
								{ r.membership === "refused" && <small>Adhésion refusée</small> }
							</div>) }
						<div className="hb-item">
							<strong>Parcours des invités</strong>
							<p>
								{ countLabel(data.metrics.opened, "ouverture") } ·{ " " }
								{ countLabel(data.metrics.first, "première présence", "premières présences") } ·{ " " }
								{ countLabel(data.metrics.second, "deuxième sortie", "deuxièmes sorties") }
							</p>
						</div>
						<Quotas data={data} busy={busy} send={change} planned={planned} />
					</div>
				) }
		</details>
	);
}

function Quotas({
	data, busy, send, planned,
}: {
	data: Access;
	busy: boolean;
	send: Update;
	planned: boolean
}) {
	const [draft, edit] = useState<Quota | null>();
	return (
		<div className="hb-list">
			<div className="hb-between">
				<h3>Clubs invités</h3>
				{ planned && !!data.clubs.length &&
					<Button tone="secondary" disabled={busy} onClick={() => edit(null)}>
						<Building2 size={17} />
						Inviter un club
					</Button> }
			</div>
			{ !data.clubs.length && <small>Aucun autre club disponible sur ce serveur.</small> }
			{ planned && draft !== undefined &&
				<form
					className="hb-item"
					key={draft?.id ?? 0}
					onSubmit={async (e) => {
						e.preventDefault();
						const f = new FormData(e.currentTarget);
						if (
							await send({
								action: "invite",
								club: draft?.club ?? Number(f.get("club")),
								step: draft ? draft.step : Number(f.get("step")) || null,
								referent: String(f.get("referent")).trim(),
								places: Number(f.get("places")),
							})
						) {
							edit(undefined);
						}
					}}
				>
					{ draft ?
						<strong>
							{ draft.name } · { draft.route }
						</strong> :
						<>
							<Field name="Association">
								<select required name="club">
									{ data.clubs.map(c =>
										<option key={c.id} value={c.id}>
											{ c.name }
										</option>) }
								</select>
							</Field>
							<Field name="Parcours">
								<select name="step">
									<option value="">Toute la sortie</option>
									{ data.steps.map(s =>
										<option key={s.id} value={s.id}>
											{ s.name }
										</option>) }
								</select>
							</Field>
						</> }
					<Field name="Référent">
						<input required name="referent" defaultValue={draft?.referent} maxLength={60} />
					</Field>
					<Field name="Places attribuées">
						<input
							required
							name="places"
							type="number"
							defaultValue={draft?.places}
							min={Math.max(1, draft?.confirmed ?? 0)}
						/>
					</Field>
					{ !!draft?.confirmed &&
						<small>Au moins { countLabel(draft.confirmed, "place") } pour conserver les inscriptions confirmées.</small> }
					<div className="hb-row">
						<Button type="submit" loading={busy}>
							Enregistrer
						</Button>
						<Button type="button" tone="secondary" disabled={busy} onClick={() => edit(undefined)}>
							Annuler
						</Button>
					</div>
				</form> }
			{ data.quotas.map(q =>
				<div className="hb-item" key={q.id}>
					<strong>
						{ q.name } · { q.route }
					</strong>
					<small>Référent · { q.referent }</small>
					<p>{ quotaLabel(q) }</p>
					{ planned &&
						<div className="hb-row">
							<Button disabled={busy} tone="secondary" onClick={() => edit(q)}>
								Modifier
							</Button>
							{ !q.confirmed &&
								<Button
									disabled={busy}
									tone="danger"
									onClick={() => send({
										action: "cancelQuota",
										quota: q.id,
									}).then(() => edit(undefined))}
								>
									Retirer
								</Button> }
						</div> }
				</div>) }
		</div>
	);
}

export function Meetings() {
	const {
		data, status, busy, send, refresh,
	} = usePanel<Meeting[]>("/meetings");
	const {
		ask, dialog,
	} = useEventDecision();
	if (!data) {
		return <Feedback status={status} retry={refresh} />;
	}
	return (
		<div className="hb-stack">
			{ dialog }
			<div className="hb-between">
				<h2>Rencontres interclubs</h2>
				<Button tone="secondary" disabled={busy} onClick={refresh}>
					Actualiser
				</Button>
			</div>
			{ !data.length && <Card>Aucun autre club ne propose de rencontre pour le moment.</Card> }
			{ data.map(m =>
				<Card className="hb-stack" key={m.event}>
					<span className="hb-chip">
						{ m.club } · { practices[m.activity] }
					</span>
					<h2>{ m.name }</h2>
					<small>
						{ dateLabel(m.start) } → { dateLabel(m.end) }
					</small>
					<p className="whitespace-pre-line">{ m.program }</p>
					{ m.quotas.map(q =>
						<div className="hb-item" data-active={q.joined} key={q.id}>
							<strong>
								{ q.route } · { q.referent }
							</strong>
							<small>{ quotaLabel(q) }</small>
							{ q.joined && <span className="hb-chip">Participation confirmée</span> }
							{ (q.joined || !m.quotas.some(other => other.joined)) && m.start > Date.now() &&
								<Button
									disabled={busy || !q.joined && q.places <= q.confirmed}
									tone={q.joined ? "secondary" : "primary"}
									onClick={async () => {
										if (!q.joined || await ask({
											title: "Quitter la rencontre ?",
											action: "Quitter",
											danger: true,
										})) {
											await send({
												action: q.joined ? "leave" : "join",
												quota: q.id,
											});
										}
									}}
								>
									{ q.joined ? "Quitter la rencontre" : q.places <= q.confirmed ? "Complet" : "M’inscrire" }
								</Button> }
						</div>) }
				</Card>) }
		</div>
	);
}

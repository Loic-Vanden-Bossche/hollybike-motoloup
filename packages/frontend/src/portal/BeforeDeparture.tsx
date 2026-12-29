import { useState } from "preact/hooks";
import {
	HeartHandshake, MessagesSquare, Users,
} from "lucide-preact";
import { toast } from "react-toastify";
import {
	dateLabel, Feedback, Field,
} from "../club/shared";
import { Button } from "../components/Button/Button";
import { useEventDecision } from "../events/EventDecision";
import {
	localMinute, instant,
} from "../events/eventValues";
import {
	civilTime, minutes,
} from "./model";
import { usePanel } from "./usePanel";

type Person = {
	member: number;
	name: string
};
type Message = {
	name: string;
	text: string;
	at: number
};
type Listing = Person & {
	sector: string;
	outbound: number;
	back?: number;
	offer: boolean
};
type Market = {
	joined: boolean;
	canOffer: boolean;
	canSearch: boolean;
	mine?: Listing;
	matches: Listing[];
	pairId?: number;
	pair?: {
		other: Listing;
		state: "requested" | "accepted" | "confirmed";
		messages: Message[]
	};
};
type Reception = {
	first: boolean;
	requested: boolean;
	volunteer: boolean;
	place?: string;
	time?: number;
	pairId?: number;
	waiting: Person[];
	partner?: Person;
	messages: Message[];
};
type Send = (body: object) => Promise<unknown>;

function Chat({
	messages, send, busy,
}: {
	messages: Message[];
	send: Send;
	busy: boolean
}) {
	return (
		<div className="hb-list">
			<strong className="hb-row">
				<MessagesSquare size={17} />
				Échange privé à deux
			</strong>
			<div className="hb-list max-h-60 overflow-y-auto">
				{ messages.map((m, i) =>
					<div key={i}>
						<small>
							{ m.name } · { dateLabel(m.at) }
						</small>
						<p className="whitespace-pre-line">{ m.text }</p>
					</div>) }
			</div>
			<form
				className="hb-list"
				onSubmit={async (e) => {
					e.preventDefault();
					const form = e.currentTarget;
					const text = String(new FormData(form).get("message")).trim();
					if (text && await send({
						action: "message",
						text,
					})) {
						form.reset();
					}
				}}
			>
				<Field name="Votre message">
					<textarea required name="message" rows={2} maxLength={300} />
				</Field>
				<Button loading={busy} type="submit" tone="secondary">
					Envoyer en privé
				</Button>
			</form>
		</div>
	);
}
function Details({ listing: l }: { listing: Listing }) {
	return (
		<>
			<strong>
				{ l.name } · { l.sector }
			</strong>
			<small>
				Aller à { civilTime(l.outbound) } · { l.back == null ? "Sans retour" : `Retour à ${civilTime(l.back)}` }
			</small>
		</>
	);
}

export function SaddleExchange({
	event,
	reload,
	initial = false,
}: {
	event: number;
	reload: () => void;
	initial?: boolean;
}) {
	const [open, show] = useState(initial);
	const {
		data, status, busy, refresh, send,
	} = usePanel<Market>(`/events/${event}/saddles`, open);
	const {
		ask, dialog,
	} = useEventDecision();
	const mine = data?.mine;
	const pair = data?.pair;
	const update: Send = async (body) => {
		const next = await send({
			...body,
			pairId: data?.pairId,
		});
		if (next && next.joined !== data?.joined || next?.pair?.state === "confirmed" && pair?.state !== "confirmed") {
			reload();
		}
		return next;
	};
	const pilot = mine?.offer;
	return (
		<details
			open={open}
			className="hb-stack mb-3 rounded-2xl border border-surface-2 p-4"
			onToggle={e => show(e.currentTarget.open)}
		>
			<summary>Groupe · Places</summary>
			{ dialog }
			{ open &&
				(!data ?
					<Feedback status={status} retry={refresh} /> :
					<div className="hb-stack">
						<div className="hb-between">
							<h3 className="hb-row">
								<Users size={17} />
								Bourse aux selles
							</h3>
							<Button tone="secondary" disabled={busy} onClick={refresh}>
								Actualiser
							</Button>
						</div>
						{ pair ?
							<div key={data.pairId} className="hb-item" data-active>
								<span className="hb-chip">
									{{
										requested: "Demande envoyée",
										accepted: "Accord du pilote",
										confirmed: "Binôme confirmé",
									}[
										pair.state
									]}
								</span>
								<Details listing={pair.other} />
								{ pair.state === "requested" && pilot &&
									<Button disabled={busy} onClick={() => update({ action: "accept" })}>
										Donner mon accord
									</Button> }
								{ pair.state === "accepted" && !pilot &&
									<Button
										disabled={busy}
										onClick={async () => {
											if (
												await ask({
													title: "Confirmer le binôme ?",
													description: "Votre inscription sera confirmée avec ce pilote si une place reste disponible.",
													action: "Confirmer",
												})
											) {
												await update({ action: "confirm" });
											}
										}}
									>
										Confirmer le binôme
									</Button> }
								{ pair.state !== "confirmed" ?
									<Button disabled={busy} tone="secondary" onClick={() => update({ action: "cancel" })}>
										Annuler l’échange
									</Button> :
									<small>Pour vous désinscrire, utilisez « Quitter la sortie ».</small> }
								<Chat messages={pair.messages} send={update} busy={busy} />
							</div> :
							mine ?
								<>
									<div className="hb-item">
										<h3>{ mine.offer ? "Ma selle" : "Ma recherche" }</h3>
										<Details listing={mine} />
										<Button disabled={busy} tone="secondary" onClick={() => update({ action: "cancel" })}>
											Retirer mon annonce
										</Button>
									</div>
									{ !data.matches.length &&
									<small>Aucun trajet compatible pour le moment. Actualisez pour voir les nouvelles annonces.</small> }
									{ data.matches.map(l =>
										<div className="hb-item" key={l.member}>
											<Details listing={l} />
											<Button
												disabled={busy} onClick={() => update({
													action: "request",
													member: l.member,
												})}
											>
												Proposer un échange privé
											</Button>
										</div>) }
								</> :
								data.canOffer || data.canSearch ?
									<form
										className="hb-list"
										onSubmit={(e) => {
											e.preventDefault();
											const f = new FormData(e.currentTarget);
											const sector = String(f.get("sector")).trim();
											if (!/^[\p{L} ’'-]{2,48}$/u.test(sector) || !/\p{L}/u.test(sector)) {
												return toast.error("Indiquez uniquement la commune, sans adresse ni numéro.");
											}
											void update({
												action: data.canOffer ? "offer" : "search",
												sector,
												outbound: minutes(f.get("outbound")),
												back: minutes(f.get("back")),
											});
										}}
									>
										<p>
											Indiquez uniquement une commune. Les trajets dans le même secteur, à une heure près et avec le même type
											de retour seront proposés.
										</p>
										<Field name="Secteur de départ">
											<input required minLength={2} maxLength={48} name="sector" placeholder="Grenoble" />
										</Field>
										<div className="hb-grid">
											<Field name="Aller">
												<input required name="outbound" type="time" />
											</Field>
											<Field name="Retour (facultatif)">
												<input name="back" type="time" />
											</Field>
										</div>
										<small>La place est attribuée après l’accord du pilote et la confirmation du passager.</small>
										<Button type="submit" loading={busy}>
											{ data.canOffer ? "Proposer une selle" : "Chercher une selle" }
										</Button>
									</form> :
									<p>
										La bourse est réservée aux pilotes inscrits sans passager et aux passagers en recherche. Fermez votre
										selle aux inscriptions directes avant de proposer un échange.
									</p> }
					</div>
				) }
		</details>
	);
}

export function Welcome({
	event, start,
}: {
	event: number;
	start: number
}) {
	const {
		data, status, busy, refresh, send,
	} = usePanel<Reception>(`/events/${event}/welcome`);
	if (!data) {
		return <Feedback status={status} retry={refresh} />;
	}
	const {
		first, requested, volunteer, partner, pairId,
	} = data;
	const update: Send = body => send({
		...body,
		pairId,
	});
	return (
		<div className="hb-stack mb-4">
			<div className="hb-between">
				<h3 className="hb-row">
					<HeartHandshake size={18} className="text-teal" />
					Avant le départ
				</h3>
				<button className="min-h-11 text-teal font-semibold" disabled={busy} onClick={refresh}>
					Actualiser
				</button>
			</div>
			{ partner ?
				<div className="hb-item" key={pairId} data-active>
					<strong>
						{ volunteer ? "Vous accueillez" : "Votre référent" } · { partner.name }
					</strong>
					<p>
						{ data.place } · { data.time && dateLabel(data.time) }
					</p>
					<Chat messages={data.messages} send={update} busy={busy} />
					<div className="hb-row">
						<Button disabled={busy} tone="secondary" onClick={() => update({ action: volunteer ? "relay" : "change" })}>
							{ volunteer ? "Proposer un relais" : "Changer de référent" }
						</Button>
						<Button disabled={busy} tone="secondary" onClick={() => update({ action: "cancel" })}>
							{ volunteer ? "Me retirer" : "Poursuivre seul" }
						</Button>
					</div>
				</div> :
				requested ?
					<div className="hb-list">
						<p>Demande envoyée. Votre inscription reste confirmée même si aucun référent n’est disponible.</p>
						<Button disabled={busy} tone="secondary" onClick={() => update({ action: "cancel" })}>
							Retirer ma demande d’accueil
						</Button>
					</div> :
					first ?
						<div className="hb-item">
							<strong>Première sortie avec le club ?</strong>
							<p>Un bénévole peut vous accueillir au départ si vous le souhaitez.</p>
							<Button disabled={busy} onClick={() => update({ action: "request" })}>
								Demander un accueil
							</Button>
						</div> :
						volunteer ?
							<div className="hb-list">
								<p>
									{ data.place } · { data.time && dateLabel(data.time) }
								</p>
								{ !data.waiting.length && <small>Personne en attente d’accueil.</small> }
								{ data.waiting.map(w =>
									<Button
										key={w.member} disabled={busy} onClick={() => update({
											action: "accept",
											member: w.member,
										})}
									>
										Accueillir { w.name }
									</Button>) }
								<Button disabled={busy} tone="secondary" onClick={() => update({ action: "cancel" })}>
									Retirer ma proposition
								</Button>
							</div> :
							<details>
								<summary>Me proposer comme référent</summary>
								<form
									className="hb-list"
									onSubmit={(e) => {
										e.preventDefault();
										const f = new FormData(e.currentTarget);
										const time = instant(String(f.get("time")));
										if (!time) {
											return toast.error("Indiquez une heure valide.");
										}
										void update({
											action: "volunteer",
											place: String(f.get("place")).trim(),
											time: +time,
										});
									}}
								>
									<Field name="Point de rencontre">
										<input required name="place" maxLength={100} />
									</Field>
									<Field name="Rendez-vous">
										<input required type="datetime-local" name="time" defaultValue={localMinute(new Date(start - 900000))} />
									</Field>
									<Button type="submit" loading={busy}>
										Proposer mon accueil
									</Button>
								</form>
							</details> }
		</div>
	);
}

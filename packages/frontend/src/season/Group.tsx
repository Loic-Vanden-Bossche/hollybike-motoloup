import {
	agendaPosition, withAgenda,
} from "../portal/model";
import { useState } from "preact/hooks";
import {
	Link, useSearchParams,
} from "react-router-dom";
import {
	Users, Plus, Clock, MapPin, Check,
} from "lucide-preact";
import { toast } from "react-toastify";
import { Button } from "../components/Button/Button";
import { Card } from "../components/Card/Card";
import {
	Field, dateLabel,
} from "../club/shared";
import { practices } from "../club/activities";
import {
	type Club, type ClubEvent, type Variant, duration, normalizedLabel, clubSessionEvent, seasonView,
} from "./model";
import { Practice } from "./Fields";

type Current = Club & { event: ClubEvent };
function newOption(event: ClubEvent): Variant {
	return {
		name: "",
		activity: event.activity === "moto" ? "road" : event.activity,
		minutes: 60,
		gear: "",
		meeting: "",
	};
}

function Plan({
	event, busy, send, close,
}: Current & { close: () => void }) {
	const [options, set] = useState(event.session?.options ?? [newOption(event), newOption(event)]);
	function update(index: number, fields: Partial<Variant>) {
		set(options.map((v, i) =>
			index === i ?
				{
					...v,
					...fields,
				} :
				v));
	}
	return (
		<Card className="hb-stack">
			<h2>Préparer les variantes</h2>
			<p>Les inscrits pourront choisir une variante. Après le premier choix, les fiches sont verrouillées.</p>
			<form
				className="hb-stack"
				onSubmit={async (e) => {
					e.preventDefault();
					const title = String(new FormData(e.currentTarget).get("title")).trim();
					if (
						!title ||
						new Set(options.map(o => normalizedLabel(o.name))).size !== options.length ||
						options.some(o => !o.gear.trim() || !o.meeting.trim() || !o.name.trim())
					) {
						toast.error("Complétez chaque fiche avec un nom distinct.");
						return;
					}
					if (
						await send({
							action: "plan",
							title,
							event: event.id,
							revision: event.session?.revision ?? 0,
							options: options.map(o => ({
								...o,
								name: o.name.trim(),
								gear: o.gear.trim(),
								meeting: o.meeting.trim(),
							})),
						})
					) {
						close();
						toast.success("Séance proposée aux inscrits.");
					}
				}}
			>
				<Field name="Objectif commun">
					<input required name="title" defaultValue={event.session?.title} maxLength={100} />
				</Field>
				<div className="sport-split">
					{ options.map((o, i) =>
						<div className="hb-item" key={i}>
							<div className="hb-between">
								<h3>Variante { i + 1 }</h3>
								{ options.length > 2 &&
									<button className="text-red" type="button" onClick={() => set(options.filter((_, k) => k !== i))}>
										Retirer
									</button> }
							</div>
							<Field name="Nom ou niveau">
								<input required maxLength={60} value={o.name} onInput={e => update(i, { name: e.currentTarget.value })} />
							</Field>
							<Practice activity={o.activity} change={activity => update(i, { activity })} />
							<Field name="Durée (min)">
								<input
									required
									type="number"
									min={1}
									max={720}
									value={o.minutes || ""}
									onInput={e => update(i, { minutes: +e.currentTarget.value })}
								/>
							</Field>
							<Field name="Matériel">
								<input required maxLength={160} value={o.gear} onInput={e => update(i, { gear: e.currentTarget.value })} />
							</Field>
							<Field name="Point de retour">
								<input
									required
									maxLength={160}
									value={o.meeting}
									onInput={e => update(i, { meeting: e.currentTarget.value })}
								/>
							</Field>
						</div>) }
				</div>
				<div className="hb-row">
					<Button type="submit" disabled={busy}>
						Publier les variantes
					</Button>
					<Button
						type="button"
						tone="secondary"
						disabled={options.length >= 6}
						onClick={() => set([...options, newOption(event)])}
					>
						<Plus size={16} />
						Ajouter une variante
					</Button>
					<Button type="button" tone="secondary" onClick={close}>
						Annuler
					</Button>
				</div>
			</form>
		</Card>
	);
}

function Choices({
	event, send, busy, ...props
}: Current) {
	const [editing, edit] = useState(false);
	const { session: s } = event;
	const future = ["Scheduled", "Pending"].includes(event.phase) && event.start > Date.now();
	const editable = future && event.manager && !s?.members?.length;
	const chosen = s?.choice != null ? s.options[s.choice] : null;
	const action = (body: object) =>
		send({
			event: event.id,
			revision: s?.revision,
			...body,
		});
	if (editing && editable) {
		return <Plan {...props} event={event} send={send} busy={busy} close={() => edit(false)} />;
	}
	return (
		<>
			{ editable &&
				<Button className="justify-self-start" tone={s ? "secondary" : "primary"} onClick={() => edit(true)}>
					{ s ? "Modifier les variantes" : "Préparer une séance" }
				</Button> }
			{ s ?
				<>
					<Card className="hb-stack">
						<div>
							<p className="sport-kicker">Objectif commun</p>
							<h2 className="mt-1">{ s.title }</h2>
						</div>
						<p>
							Le responsable voit votre participation et la variante choisie. Votre ressenti, vos mesures et votre tracé
							restent privés.
						</p>
						<div className="sport-split">
							{ s.options.map((o, i) =>
								<div key={i} className="hb-item" data-active={s.choice === i}>
									<div className="hb-between">
										<h3>{ o.name }</h3>
										<span className="hb-chip">
											<Clock size={14} />
											{ duration(o.minutes * 60) }
										</span>
									</div>
									<span>
										{ practices[o.activity] } · { o.gear }
									</span>
									<small className="hb-row">
										<MapPin size={15} />
										Retour · { o.meeting }
									</small>
									{ s.choice === i ?
										<strong className="text-teal hb-row">
											<Check size={16} />
											Ma séance
										</strong> :
										future &&
											<Button
												disabled={busy}
												tone={chosen ? "secondary" : "primary"}
												onClick={() =>
													action({
														action: "choose",
														choice: i,
													})}
											>
												{ chosen ? "Changer pour cette variante" : "Choisir ma séance" }
											</Button> }
								</div>) }
						</div>
						{ chosen &&
							<div className="hb-row">
								{ future &&
									<Link
										className="ui-trigger px-4 py-3"
										to={`/saison?${new URLSearchParams({
											sortie: String(event.id),
											pratique: chosen.activity,
											minutes: String(chosen.minutes),
											nom: chosen.name,
										})}`}
									>
										Préparer ma séance au calendrier
									</Link> }
								<button
									type="button"
									className="text-red"
									disabled={busy}
									onClick={() =>
										action({
											action: "choose",
											choice: null,
										})}
								>
									Retirer mon choix
								</button>
							</div> }
						{ chosen &&
							<small>
								Changer ou retirer votre choix efface toute durée partagée. Votre calendrier personnel se modifie séparément.
							</small> }
					</Card>
					{ chosen &&
						<Card className="hb-list">
							<h3>Mon résultat · facultatif</h3>
							<p>{ s.seconds != null ? `Durée partagée · ${duration(s.seconds)}` : "Aucune mesure partagée." }</p>
							<form
								className="hb-row"
								onSubmit={async (e) => {
									e.preventDefault();
									const seconds = Number(new FormData(e.currentTarget).get("seconds"));
									if (
										await action({
											action: "share",
											seconds,
										})
									) {
										toast.success("Seule la durée est partagée avec l’encadrant.");
									}
								}}
							>
								<Field name="Durée à partager (secondes)">
									<input name="seconds" type="number" min={1} max={172800} required defaultValue={s.seconds ?? ""} />
								</Field>
								<Button type="submit" tone="secondary" disabled={busy}>
									Partager ma durée
								</Button>
								{ s.seconds != null &&
									<button
										className="text-red"
										type="button"
										disabled={busy}
										onClick={() =>
											action({
												action: "share",
												seconds: null,
											})}
									>
										Retirer le partage
									</button> }
							</form>
						</Card> }
					{ event.manager &&
						<Card className="hb-list">
							<h3>Participants · { s.members.length }</h3>
							{ s.members.map((m, i) =>
								<div className="hb-between" key={i}>
									<strong>{ m.name }</strong>
									<span>{ s.options[m.choice]?.name }</span>
									<small>{ m.seconds != null ? duration(m.seconds) : "Résultat privé" }</small>
								</div>) }
							{ !s.members.length && <p>Les choix des membres apparaîtront ici.</p> }
						</Card> }
				</> :
				<Card>Aucune séance publiée pour cette sortie.</Card> }
		</>
	);
}

export function Group(props: Club) {
	const [params, change] = useSearchParams();
	const { events } = props.board;
	const request = params.get("sortie");
	const event = clubSessionEvent(events, request);
	const fromRide = event && params.get("origine") === "membre";
	const fromOffice = event && params.get("origine") === "bureau";
	const back = fromOffice ? `/events/${event.id}` :
		withAgenda(fromRide ? `/balades/${event.id}` : "/balades", agendaPosition(params));
	return (
		<>
			<Card className="hb-stack">
				<div className="hb-between">
					<h2 className="hb-row">
						<Users size={20} className="text-teal" />
						Séances du club
					</h2>
					<Link className="text-teal font-semibold" to={back}>
						{ fromOffice || fromRide ? "Retour à la sortie →" : "Mes balades →" }
					</Link>
				</div>
				{ events.length > 0 ?
					<>
						<Field name="Sortie du club">
							<select
								value={event?.id ?? ""}
								disabled={props.busy}
								onChange={(e) => {
									const next = seasonView(params, "club");
									next.set("sortie", e.currentTarget.value);
									change(next);
								}}
							>
								{ !event && <option value="" disabled>Choisir une autre sortie</option> }
								{ events.map(o =>
									<option key={o.id} value={o.id}>
										{ o.name } · { dateLabel(o.start) } · { o.manager ? "Encadrant" : "Participant" }
									</option>) }
							</select>
						</Field>
						{ !event &&
							<small role="alert">La sortie demandée n’est plus disponible. Choisissez une autre sortie pour continuer.</small> }
					</> :
					<p>Inscrivez-vous à une sortie du club pour retrouver ses séances collectives.</p> }
			</Card>
			{ event && <Choices key={`${event.id}.${event.session?.revision}.${event.session?.choice}`} event={event} {...props} /> }
		</>
	);
}

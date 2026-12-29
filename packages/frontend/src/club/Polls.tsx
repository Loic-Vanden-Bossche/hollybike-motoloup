import { useState } from "preact/hooks";
import {
	Link, useNavigate, useParams,
} from "react-router-dom";
import {
	ArrowLeft, Check, Plus, Users, Vote,
} from "lucide-preact";
import { toast } from "react-toastify";
import { useApi } from "../utils/useApi";
import { Button } from "../components/Button/Button";
import { Card } from "../components/Card/Card";
import {
	cents, euros, instant,
} from "../events/eventValues";
import { useEventDecision } from "../events/EventDecision";
import {
	dateLabel, Feedback, Field, useAction,
} from "./shared";

type Slot = {
	start: number;
	finish: number;
};
type Ride = {
	destination: string;
	level: string;
	cost: number;
};
type Summary = {
	id: number;
	title: string;
	author: string;
	open: boolean;
	answered: boolean;
	manager: boolean;
	converted: boolean;
	dates: number;
	rides: number;
};
type Poll = {
	notify?: boolean;
	id: number;
	revision: number;
	author: string;
	manager: boolean;
	open: boolean;
	now: number;
	question: {
		title: string;
		note?: string;
		slots: Slot[];
		rides: Ride[];
	};
	mine?: {
		picks: number[];
		passenger?: boolean;
		maxCost?: number;
	};
	tally: {
		responses: number;
		scores: {
			id: number;
			members: number;
			guests: number;
		}[];
	};
	recommended?: number;
	selected?: number;
	event?: number;
};
const levels: Record<string, string> = {
	easy: "Facile",
	moderate: "Intermédiaire",
	technical: "Technique",
};
const path = "/ride-polls";
export function Polls() {
	const { id } = useParams();
	const navigate = useNavigate();
	const [tick, refresh] = useState(0);
	const list = useApi<Summary[]>(path, [tick], { if: !id });
	const poll = useApi<Poll>(`${path}/${id}`, [tick], { if: !!id && id !== "new" });
	const retry = () => refresh(t => t + 1);
	if (id) {
		return (
			<div className="hb-stack hb-enter">
				<Link to="/polls" className="hb-row">
					<ArrowLeft size={17} />
					Sondages du club
				</Link>
				{ id === "new" ?
					<Create /> :
					poll.data ?
						<Answers key={`${id}-${poll.data.revision}`} poll={poll.data} retry={retry} /> :
						<Feedback status={poll.status} retry={retry} /> }
			</div>
		);
	}
	return (
		<div className="hb-stack hb-enter">
			<div className="hb-between">
				<div className="hb-row">
					<Vote className="text-teal" />
					<h2>Choisir la prochaine sortie</h2>
				</div>
				<Button onClick={() => navigate("/polls/new")}>
					<Plus size={18} />
					Nouveau sondage
				</Button>
			</div>
			{ !list.data ?
				<Feedback status={list.status} retry={retry} /> :
				!list.data.length ?
					<Card>Proposez des dates et des destinations au club pour recueillir les disponibilités.</Card> :
					[true, false].map((open) => {
						const rows = list.data!.filter(s => s.open === open);
						return (
							rows.length > 0 &&
							<section key={String(open)} className="hb-stack">
								<h3>
									{ open ? "En cours" : "Clôturés" } · { rows.length }
								</h3>
								<div className="grid gap-4 xl:grid-cols-2">
									{ rows.map(item =>
										<Link key={item.id} to={`/polls/${item.id}`}>
											<Card hover className="hb-stack h-full">
												<div className="hb-between">
													<span className="hb-chip">
														{ item.converted ?
															"Sortie créée" :
															item.answered ?
																<>
																	<Check />
																	Répondu
																</> :
																open ?
																	"Vote ouvert" :
																	"Résultats" }
													</span>
													<small>{ item.manager ? "Votre sondage" : item.author }</small>
												</div>
												<h2 className="text-text">{ item.title }</h2>
												<small>
													{ item.dates } créneau{ item.dates > 1 ? "x" : "" } · { item.rides } parcours
												</small>
											</Card>
										</Link>) }
								</div>
							</section>

						);
					}) }
		</div>
	);
}

function Create() {
	const navigate = useNavigate();
	const {
		run, busy,
	} = useAction();
	const [dates, resize] = useState(1);
	const [rides, setRides] = useState(1);
	return (
		<Card className="hb-stack">
			<form
				className="hb-stack"
				onSubmit={(e) => {
					e.preventDefault();
					const f = new FormData(e.currentTarget);
					const text = (k: string) => String(f.get(k) ?? "").trim();
					const slots = Array.from({ length: dates }, (_, i) => ({
						start: instant(text(`start${i}`))?.getTime(),
						finish: instant(text(`end${i}`))?.getTime(),
					}));
					const options = Array.from({ length: rides }, (_, i) => ({
						destination: text(`ride${i}`),
						level: text(`level${i}`),
						cost: cents(text(`cost${i}`)),
					}));
					if (!text("title") || options.some(r => !r.destination || r.cost == null || r.cost > 10000000)) {
						return toast.error("Indiquez un titre, chaque destination et son budget.");
					}
					if (slots.some(s => !s.start || !s.finish || s.start <= Date.now() || s.finish <= s.start)) {
						return toast.error("Choisissez des dates futures avec une arrivée après le départ.");
					}
					run<Poll>(
						path,
						{
							title: text("title"),
							note: text("note"),
							slots,
							rides: options,
						},
						p => navigate(`/polls/${p.id}`, { replace: true }),
					);
				}}
			>
				<h2>Nouveau sondage</h2>
				<Field name="Titre">
					<input required name="title" maxLength={100} placeholder="Notre prochaine escapade" />
				</Field>
				<Field name="Précisions pour le club">
					<textarea name="note" maxLength={600} />
				</Field>
				<h3>Créneaux · heure locale</h3>
				{ Array.from({ length: dates }, (_, i) =>
					<div className="hb-grid" key={`s${i}`}>
						<Field name={`Départ ${i + 1}`}>
							<input required name={`start${i}`} type="datetime-local" />
						</Field>
						<Field name="Retour">
							<input required name={`end${i}`} type="datetime-local" />
						</Field>
					</div>) }
				<div className="hb-row">
					<Button type="button" tone="secondary" disabled={dates >= 6} onClick={() => resize(dates + 1)}>
						Ajouter une date
					</Button>
					{ dates > 1 &&
						<button type="button" onClick={() => resize(dates - 1)}>
							Retirer la dernière
						</button> }
				</div>
				<h3>Parcours</h3>
				{ Array.from({ length: rides }, (_, i) =>
					<div key={`r${i}`} className="hb-grid">
						<Field name={`Destination ${i + 1}`}>
							<input required name={`ride${i}`} maxLength={80} />
						</Field>
						<Field name="Difficulté">
							<select name={`level${i}`}>
								{ Object.entries(levels).map(([v, label]) =>
									<option value={v} key={v}>
										{ label }
									</option>) }
							</select>
						</Field>
						<Field name="Budget par personne (€)">
							<input required name={`cost${i}`} inputMode="decimal" placeholder="25,00" />
						</Field>
					</div>) }
				<div className="hb-row">
					<Button type="button" tone="secondary" disabled={rides >= 6} onClick={() => setRides(rides + 1)}>
						Ajouter un parcours
					</Button>
					{ rides > 1 &&
						<button type="button" onClick={() => setRides(rides - 1)}>
							Retirer le dernier
						</button> }
				</div>
				<div className="hb-between">
					<small>Les propositions sont définitives dès l’ouverture du vote.</small>
					<Button type="submit" loading={busy}>
						Ouvrir au vote
					</Button>
				</div>
			</form>
		</Card>
	);
}
function Answers({
	poll: p, retry,
}: {
	poll: Poll;
	retry: () => void
}) {
	const {
		slots, rides,
	} = p.question;
	const {
		busy, run,
	} = useAction();
	const {
		ask, dialog,
	} = useEventDecision();
	const [picks, set] = useState(() => p.mine?.picks.filter(i => slots[i % slots.length].start > p.now) ?? []);
	const [budget, cost] = useState(p.mine?.maxCost != null ? String(p.mine.maxCost / 100) : "");
	const [notify, setNotify] = useState(!!p.notify);
	const [passenger, duo] = useState(!!p.mine?.passenger);
	const navigate = useNavigate();
	const maximum = budget.trim() ? cents(budget) : undefined;
	const max = Math.max(1, ...p.tally.scores.map(s => s.members + s.guests));
	const ride = (i: number) => rides[Math.floor(i / slots.length)];
	async function change(action: string, selected?: number) {
		const closing = action === "draft" || action === "close";
		if (
			closing &&
			!await ask({
				title: action === "draft" ? "Créer un brouillon à partir de ce choix ?" : "Clôturer les votes ?",
				description: "Les résultats seront figés et les votes individuels effacés.",
				action: action === "draft" ? "Créer le brouillon" : "Clôturer",
			})
		) {
			return;
		}
		if (
			action === "vote" &&
			picks.length &&
			budget.trim() &&
			(maximum == null || picks.some(i => ride(i).cost > maximum))
		) {
			return toast.error("Le budget maximum doit couvrir tous vos choix.");
		}
		const answer =
			action === "vote" ?
				{
					picks,
					passenger: !!picks.length && passenger,
					maxCost: picks.length ? maximum : undefined,
				} :
				undefined;
		run<Poll>(
			`${path}/${p.id}`,
			{
				action,
				selected,
				revision: p.revision,
				notify: action === "vote" ? notify && !!picks.length : undefined,
				answer,
			},
			(result) => {
				if (action === "draft" && result.event) {
					navigate(`/events/${result.event}`);
					return;
				}
				toast.success("Sondage mis à jour");
				retry();
			},
		);
	}
	return (
		<Card className="hb-stack">
			{ dialog }
			<div className="hb-between">
				<h2>{ p.question.title }</h2>
				<Button tone="secondary" disabled={busy} onClick={retry}>
					Actualiser
				</Button>
			</div>
			<div className="hb-row">
				<span className="hb-chip">
					<Users />
					{ p.tally.responses } réponse{ p.tally.responses > 1 ? "s" : "" }
				</span>
				<small>
					{ p.author } · { p.open ? "Plusieurs choix possibles" : "Vote clos" }
				</small>
			</div>
			{ p.question.note && <p>{ p.question.note }</p> }
			{ p.tally.scores.map((s) => {
				const r = ride(s.id),
					slot = slots[s.id % slots.length],
					n = s.members + s.guests;
				const available = p.open && slot.start > p.now;
				return (
					<div key={s.id} className="hb-item" data-active={picks.includes(s.id) || p.selected === s.id}>
						<div className="hb-between">
							<label>
								{ available &&
									<input
										type="checkbox"
										checked={picks.includes(s.id)}
										onChange={() => set(picks.includes(s.id) ? picks.filter(i => i !== s.id) : [...picks, s.id])}
									/> }
								<strong>{ r.destination }</strong>
							</label>
							{ p.selected === s.id ?
								<span className="hb-chip">Retenu</span> :
								p.recommended === s.id && <span className="hb-chip">Choix en tête</span> }
						</div>
						<small>
							{ dateLabel(slot.start) } → { dateLabel(slot.finish) } · { levels[r.level] } · { euros(r.cost) }
						</small>
						<progress aria-label="Personnes disponibles" value={n} max={max} />
						<div className="hb-between">
							<span>
								{ s.members } membre{ s.members > 1 ? "s" : "" } · { s.guests } passager{ s.guests > 1 ? "s" : "" }
							</span>
							{ p.manager && available && n > 0 &&
								<Button tone="secondary" disabled={busy} onClick={() => change("draft", s.id)}>
									Créer le brouillon
								</Button> }
						</div>
					</div>
				);
			}) }
			{ p.open &&
				<>
					<h3>Mon vote</h3>
					<div className="hb-row">
						<label>
							<input
								type="checkbox"
								disabled={!picks.length}
								checked={passenger && !!picks.length}
								onChange={() => duo(!passenger)}
							/>
							Avec un passager
						</label>
						<Field name="Mon budget maximum (€)">
							<input
								inputMode="decimal"
								value={budget}
								disabled={!picks.length}
								onInput={e => cost(e.currentTarget.value)}
							/>
						</Field>
					</div>
					<div className="hb-row">
						<label className="flex items-center min-h-11 w-full">
							<input type="checkbox" checked={notify && !!picks.length} disabled={busy || !picks.length} onChange={e => setNotify(e.currentTarget.checked)}/>
							Préviens-moi si ce choix est retenu
						</label>
						<Button loading={busy} onClick={() => change("vote")}>
							{ picks.length ? "Enregistrer mon vote" : "Aucune disponibilité" }
						</Button>
						{ p.mine &&
							<Button tone="secondary" disabled={busy} onClick={() => change("withdraw")}>
								Retirer ma réponse
							</Button> }
						{ p.manager &&
							<Button tone="secondary" disabled={busy} onClick={() => change("close")}>
								Clôturer sans sortie
							</Button> }
					</div>
				</> }
			{ !p.open && p.notify && <Button disabled={busy} tone="secondary" onClick={() => change("unsubscribe")}>Me désabonner du rappel</Button> }
			{ p.event && <Link to={`/events/${p.event}`}>Ouvrir la sortie créée →</Link> }
		</Card>
	);
}

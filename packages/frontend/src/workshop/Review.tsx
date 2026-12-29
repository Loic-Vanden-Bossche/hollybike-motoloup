import { useState } from "preact/hooks";
import { toast } from "react-toastify";
import { Link } from "react-router-dom";
import {
	Download, GitCompare, Check,
} from "lucide-preact";
import { useUser } from "../user/useUser";
import {
	apiResponseRaw, useApi,
} from "../utils/useApi";
import { TList } from "../types/TList";
import { TJourney } from "../types/TJourney";
import {
	Field, Feedback, download, dateLabel,
} from "../club/shared";
import { practices } from "../club/activities";
import { distance } from "../journey/metrics";
import { Card } from "../components/Card/Card";
import { Button } from "../components/Button/Button";
import { useEventDecision } from "../events/EventDecision";
import {
	type View,
	type Step,
	type Send,
	type Proposal,
	type Route,
	concurrent,
	duration,
	impact,
	mayPublish,
} from "./model";
import { Comparison } from "./Comparison";

export type Part = {
	view: View;
	step: Step;
	send: Send;
	busy: boolean;
	path: string
};
const states = {
	pending: "À relire",
	approved: "Approuvée",
	declined: "Refusée",
	published: "Publiée",
};
function Changes({
	current, other,
}: {
	current: Route;
	other: Route
}) {
	const delta = impact(current, other);
	return (
		<div className="hb-list">
			<div className="hb-row">
				<span className="hb-chip">
					{ delta.minutes == null ?
						"Durée inconnue" :
						`${delta.minutes > 0 ? "+" : ""}${duration(delta.minutes)} avec les pauses` }
				</span>
				<span className="hb-chip">
					{ delta.meters == null ?
						"Distance inconnue" :
						`${delta.meters === 0 ? "" : delta.meters > 0 ? "+" : "−"}${distance(Math.abs(delta.meters))}` }
				</span>
			</div>
			{ delta.lost.length > 0 &&
				<p className="text-yellow">
					Pauses absentes aux passages { delta.lost.join(", ") }. Vérifiez le nouvel ordre des arrêts.
				</p> }
		</div>
	);
}
function FileGPX({
	path, step, version,
}: {
	path: string;
	step: Step;
	version: number
}) {
	const [busy, wait] = useState(false);
	return (
		<Button
			tone="secondary"
			loading={busy}
			onClick={async () => {
				wait(true);
				try {
					const response = await apiResponseRaw(`${path}/${step.id}/gpx?version=${version}`);
					if (!response.ok) { throw Error(); }
					download(await response.blob(), `etape-${step.id}-${step.activity}-v${version}.gpx`);
				} catch {
					toast.error("Export indisponible. Actualisez le parcours.");
				} finally {
					wait(false);
				}
			}}
		>
			<Download size={16} />
			GPX · { practices[step.activity] } · v{ version }
		</Button>
	);
}
function ProposalActions({
	view,
	step,
	proposal: p,
	send,
	busy,
}: { proposal: Proposal } & Pick<Part, "view" | "step" | "send" | "busy">) {
	const {
		ask, dialog,
	} = useEventDecision();
	const stale = p.base !== step.base;
	const editable = (view.phase === "Pending" || view.phase === "Scheduled") && view.start > Date.now();
	if (!["pending", "approved"].includes(p.state)) { return null; }
	if (!editable) {
		return (
			<p className="text-yellow">
				{ view.phase === "Now" ?
					"Sortie en cours. Utilisez le plan B collectif à l’arrêt." :
					"Révision fermée pour cette sortie." }
			</p>
		);
	}
	if (stale) {
		return (
			<div className="hb-list">
				<p className="text-yellow">
					Une nouvelle version a été publiée. Comparez les tracés avant de proposer cette variante sur la version{ " " }
					{ step.version }.
				</p>
				<Button
					loading={busy}
					tone="secondary"
					onClick={() =>
						send({
							action: "propose",
							step: step.id,
							base: step.base,
							journey: p.route.journey,
							text: p.text,
							pauses: p.route.pauses,
						})}
				>
					Proposer sur la version { step.version }
				</Button>
			</div>
		);
	}
	async function decide(action: "approve" | "decline" | "publish") {
		if (
			action === "publish" &&
			!await ask({
				title: `Publier la version ${step.version + 1} ?`,
				action: "Publier cette version",
				description:
					<>
						<p>
							{ step.name } · { p.route.name }
						</p>
						<Changes current={step.current} other={p.route} />
						<p>
							{ step.affected } participant{ step.affected > 1 ? "s" : "" } · { step.groups.join(", ") || "Tous les groupes de cette étape" }
						</p>
						<p>
							Les participants devront télécharger la nouvelle copie. La version { step.version } restera dans
							l’historique.
						</p>
					</>,
			})
		) { return; }
		if (await send({
			action,
			step: step.id,
			base: step.base,
			id: p.id,
		})) {
			toast.success(action === "publish" ?
				"Version publiée. Nouvelle copie à télécharger." :
				action === "approve" ?
					"Proposition approuvée" :
					"Proposition refusée");
		}
	}
	return view.manager ?
		<div className="hb-row">
			{ dialog }
			{ p.state === "pending" &&
				<Button loading={busy} onClick={() => decide("approve")}>
					<Check size={17} />
					Approuver la variante
				</Button> }
			{ mayPublish(view, step, p, Date.now()) &&
				<Button loading={busy} onClick={() => decide("publish")}>
					Publier cette version
				</Button> }
			<Button tone="danger" disabled={busy} onClick={() => decide("decline")}>
				Refuser
			</Button>
		</div> :
		<small>La validation et la publication reviennent au responsable de la sortie.</small>;
}

export function Review({
	view,
	step,
	send,
	path,
	busy,
	selection,
	select,
}: {
	selection: string;
	select: (v: string) => void
} & Part) {
	const { user } = useUser();
	const [text, comment] = useState("");
	const [km, at] = useState("");
	const [description, describe] = useState("");
	const [journey, pick] = useState(0);
	const [open, form] = useState(false);
	const [size, load] = useState(50);
	const [pauses, pause] = useState("");
	const [compare, swap] = useState(false);
	const [version, base] = useState(step.base);
	const available = (view.phase === "Pending" || view.phase === "Scheduled") && view.start > Date.now();
	const library = useApi<TList<TJourney>>(
		`/journeys?id_association=eq:${user?.association.id}&per_page=${size}`,
		[size],
		{ if: open },
	);
	const options = library.data?.data.filter(j => j.file && j.id !== step.current.journey) ?? [];
	const proposed =
		step.proposals.find(p => `p${p.id}` === selection) ??
		(!selection ? step.proposals.find(p => p.state === "pending" || p.state === "approved") : undefined);
	const previous = step.history.find(h => `v${h.version}` === selection);
	const other = proposed?.route ?? previous?.route;
	const differences = proposed ? concurrent(step, proposed) : [];
	const requested = pauses.trim() ? pauses.trim().split(/[ ,]+/).map(Number) : [];
	const invalid =
		requested.length > 0 &&
		(requested.length < 2 ||
			requested.length > 24 ||
			requested.some(v => !Number.isInteger(v) || v < 0 || v > 180));
	const changed = step.base !== version;
	return (
		<div className="hb-split">
			<Card className="hb-stack">
				<h2>Contributions</h2>
				{ view.manager && available ?
					<Field name="Responsable de cette étape">
						<select
							key={step.assignee ?? "none"}
							disabled={busy}
							value={step.assignee ?? ""}
							onChange={async (e) => {
								const element = e.currentTarget,
									member = Number(element.value) || null;
								element.value = String(step.assignee ?? "");
								await send({
									action: "assign",
									step: step.id,
									member,
								});
							}}
						>
							<option value="">À attribuer</option>
							{ view.members.filter(m => step.reviewers.includes(m.id)).map(m =>
								<option key={m.id} value={m.id}>
									{ m.name }
								</option>) }
						</select>
					</Field> :
					<p>Responsable · { step.reviewerName ?? "À attribuer" }</p> }
				<div className="hb-list">
					{ step.proposals.map(p =>
						<button key={p.id} className="hb-item" aria-pressed={p === proposed} onClick={() => select(`p${p.id}`)}>
							<span className="hb-between">
								<strong>{ p.route.name }</strong>
								<span className="hb-chip">{ states[p.state] }</span>
							</span>
							<small>
								{ p.author } · { dateLabel(p.at) }
							</small>
							{ p.text }
						</button>) }
					{ !step.proposals.length && <p>Cette étape n’a pas encore de proposition.</p> }
				</div>
				{ available &&
					<>
						<Button
							tone="secondary"
							onClick={() => {
								form(!open);
								if (!open && !description) { base(step.base); }
							}}
						>
							{ open ? "Fermer le formulaire" : "Proposer une variante" }
						</Button>
						{ open &&
							<form
								className="hb-list"
								onSubmit={async (e) => {
									e.preventDefault();
									const result = await send({
										action: "propose",
										step: step.id,
										base: version,
										journey,
										text: description.trim(),
										pauses: requested.length ? requested : undefined,
									});
									if (result) {
										form(false);
										describe("");
										pick(0);
										pause("");
										const fresh = result.steps
											.find(s => s.id === step.id)
											?.proposals.find(p => !step.proposals.some(old => old.id === p.id));
										if (fresh) { select(`p${fresh.id}`); }
									}
								}}
							>
								{ library.data ?
									<>
										<Field name="Parcours du club">
											<select value={journey} required onChange={e => pick(+e.currentTarget.value)}>
												<option value="0">Choisir dans la bibliothèque</option>
												{ options.map(j =>
													<option key={j.id} value={j.id}>
														{ j.name } · { distance(j.totalDistance) }
													</option>) }
											</select>
										</Field>
										{ library.data.total_data > size &&
											<Button type="button" tone="secondary" onClick={() => load(size + 50)}>
												Afficher plus
											</Button> }
									</> :
									<Feedback status={library.status} retry={() => load(size + 1)} /> }
								<Field name="Pourquoi changer cette portion ?">
									<textarea
										maxLength={600}
										required
										value={description}
										onInput={e => describe(e.currentTarget.value)}
									/>
								</Field>
								<Field name="Pauses en minutes par passage (facultatif)">
									<input placeholder="0, 15, 0" value={pauses} onInput={e => pause(e.currentTarget.value)} />
								</Field>
								{ invalid && <p role="alert">Indiquez de 2 à 24 durées entre 0 et 180 minutes.</p> }
								{ changed &&
									<Button tone="secondary" type="button" onClick={() => base(step.base)}>
										Reprendre sur la version { step.version }
									</Button> }
								<Button
									type="submit"
									disabled={!description.trim() || !journey || invalid || changed}
									loading={busy}
								>
									Envoyer la proposition
								</Button>
							</form> }
					</> }
				<h3>Commentaires</h3>
				{ step.comments.map((item, i) =>
					<div className="hb-item" key={i}>
						<strong>
							{ item.author }
							{ item.km != null && ` · km ${item.km}` }
						</strong>
						{ item.text }
						<small>{ dateLabel(item.at) }</small>
					</div>) }
				{ available &&
					<form
						className="hb-list"
						onSubmit={async (e) => {
							e.preventDefault();
							if (await send({
								action: "comment",
								step: step.id,
								text: text.trim(),
								km: km ? +km : undefined,
							})) {
								comment("");
								at("");
							}
						}}
					>
						<Field name="Repère kilométrique (facultatif)">
							<input type="number" step="0.1" min={0} value={km} onInput={e => at(e.currentTarget.value)} />
						</Field>
						<Field name="Commentaire">
							<textarea required maxLength={600} value={text} onInput={e => comment(e.currentTarget.value)} />
						</Field>
						<Button type="submit" tone="secondary" disabled={!text.trim()} loading={busy}>
							Commenter
						</Button>
					</form> }
			</Card>
			<Card className="hb-stack">
				<div className="hb-between">
					<h2 className="hb-row">
						<GitCompare size={20} className="text-teal" />
						Historique du roadbook
					</h2>
					<span className="hb-chip">Version { step.version }</span>
				</div>
				<strong>
					{ step.current.name } · { distance(step.current.meters ?? undefined) } ·{ " " }
					{ step.current.minutes == null ? "Durée inconnue" : duration(step.current.minutes) }
				</strong>
				{ other &&
					<div className="hb-tabs">
						<button aria-pressed={!compare} onClick={() => swap(false)}>
							Actuel
						</button>
						<button aria-pressed={compare} onClick={() => swap(true)}>
							{ previous ? `Version ${previous.version}` : "Proposition" }
						</button>
					</div> }
				<Comparison
					current={compare && other ? other.lines : step.current.lines}
					others={other ? compare ? step.current.lines : other.lines : []}
					title={compare && other ? other.name : step.current.name}
					alternate={compare ? step.current.name : other?.name}
				/>
				{ other &&
					<>
						<h3>Comparer · { other.name }</h3>
						<Changes current={step.current} other={other} />
						<p>
							{ step.affected } participant{ step.affected > 1 ? "s" : "" } · { step.groups.join(", ") || "Tous les groupes de cette étape" }
						</p>
					</> }
				{ differences.length > 0 &&
					<div className="hb-item">
						<strong className="text-yellow">Variantes concurrentes de cette portion</strong>
						{ differences.map(p =>
							<button className="text-teal text-left font-semibold" key={p.id} onClick={() => select(`p${p.id}`)}>
								Comparer { p.route.name } · { p.author }
							</button>) }
					</div> }
				{ proposed && <ProposalActions view={view} step={step} proposal={proposed} send={send} busy={busy} /> }
				{ view.phase === "Now" &&
					<Link className="text-teal" to={`/events/${view.event}`}>
						Sortie en cours · Utiliser le plan B collectif
					</Link> }
				<div className="hb-row">
					<FileGPX path={path} step={step} version={step.version} />
					{ previous && <FileGPX path={path} step={step} version={previous.version} /> }
					{ previous && available && view.manager &&
						<Button
							loading={busy}
							onClick={() =>
								send({
									action: "restore",
									step: step.id,
									base: step.base,
									version: previous.version,
									text: `Reprise de la version ${previous.version}`,
								})}
						>
							Proposer cette version
						</Button> }
				</div>
				{ step.version > 1 &&
					<p>La copie précédente reste utilisable. Téléchargez la version { step.version } sur votre téléphone.</p> }
				{ step.history.map(h =>
					<button
						className="hb-item"
						key={h.version}
						aria-pressed={previous === h}
						onClick={() => select(`v${h.version}`)}
					>
						<strong>
							Version { h.version } · { h.route.name }
						</strong>
						Remplacée le { dateLabel(h.at) }
					</button>) }
			</Card>
		</div>
	);
}

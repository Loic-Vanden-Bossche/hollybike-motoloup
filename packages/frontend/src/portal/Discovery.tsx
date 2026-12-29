import {
	useState, useEffect, useRef,
} from "preact/hooks";
import {
	Link, useNavigate,
} from "react-router-dom";
import { toast } from "react-toastify";
import {
	Ticket, Clock3, CircleCheck,
} from "lucide-preact";
import {
	Activity, practices,
} from "../club/activities";
import {
	dateLabel, Feedback, Field, problem,
} from "../club/shared";
import { Button } from "../components/Button/Button";
import { useEventDecision } from "../events/EventDecision";
import { useUser } from "../user/useUser";
import { api } from "../utils/useApi";
import { Join } from "./Join";

type Guest = {
	club: string;
	event: number;
	name: string;
	activity: Activity;
	start: number;
	end: number;
	rules: string;
	attended: boolean;
	state: "preview" | "pending" | "accepted";
	pass?: string;
	program?: string;
	membership: "none" | "requested" | "approved" | "refused";
	feedback?: string;
	contact: boolean;
	others: {
		link: string;
		name: string;
		start: number;
		activity: Activity
	}[];
};

export function Discovery({
	link, pass,
}: {
	link: string | null;
	pass: string | null
}) {
	const navigate = useNavigate();
	const { user } = useUser();
	const [data, set] = useState<Guest>();
	const [status, record] = useState(0);
	const [busy, wait] = useState(false);
	const [closed, close] = useState("");
	const {
		ask, dialog,
	} = useEventDecision();
	const request = useRef<AbortController | null>(null);
	const writing = useRef(false);
	function clear(reason: string) {
		set(undefined);
		close(reason);
		// Remove the bearer secret from the current history entry.
		window.history.replaceState(window.history.state, "", "/discovery");
	}
	async function call(action: string, fields?: object) {
		const read = action === "preview" || action === "status";
		if (writing.current || closed) {
			return;
		}
		request.current?.abort();
		const controller = new AbortController();
		request.current = controller;
		writing.current = !read;
		wait(!read);
		const attaching = action === "link";
		const response = await api<Guest>(attaching ? "/discovery/link" : "/discovery", {
			method: "POST",
			body: attaching ? { pass } : {
				action,
				...pass ? { pass } : { link },
				...fields,
			},
			anonymous: !attaching,
			signal: controller.signal,
			parseDates: false,
		});
		if (controller.signal.aborted) {
			return;
		}
		writing.current = false;
		wait(false);
		if (response.status === 410 || response.status === 404 || read && [400, 403].includes(response.status)) {
			clear("Ce lien a expiré, a été refusé ou révoqué. Demandez une nouvelle invitation au club.");
			return;
		}
		if (attaching && response.status === 204) {
			clear("Participation rattachée à votre compte.");
			navigate("/balades", { replace: true });
			return;
		}
		if (action === "withdraw" && response.status >= 200 && response.status < 300) {
			clear("Votre demande a été retirée. Votre place est libérée.");
			return;
		}
		if (!response.data) {
			if (read) {
				set(undefined);
				record(response.status);
			} else {
				toast.error(attaching ?
					"Utilisez le compte du même club avec l’adresse de votre demande." :
					response.status === 409 && action === "membership" ?
						"Le responsable doit d’abord pointer votre présence." :
						problem(response.status));
			}
			return;
		}
		if (action === "request" && response.data.pass) {
			navigate(`/discovery#pass=${encodeURIComponent(response.data.pass)}`, { replace: true });
			return;
		}
		set(response.data);
		if (!read) {
			toast.success(action === "feedback" ? "Retour transmis au club" : "Demande envoyée");
		}
	}
	const refresh = () => call(pass ? "status" : "preview");
	useEffect(() => {
		if (closed) {
			return;
		}
		void refresh();
		const update = () => {
			if (!document.hidden && pass) {
				void refresh();
			}
		};
		const interval = setInterval(update, 30000);
		document.addEventListener("visibilitychange", update);
		window.addEventListener("pageshow", update);
		return () => {
			request.current?.abort();
			clearInterval(interval);
			document.removeEventListener("visibilitychange", update);
			window.removeEventListener("pageshow", update);
		};
	}, [closed]);
	if (closed) {
		return <p role="status">{ closed }</p>;
	}
	if (!data) {
		return <Feedback status={status} retry={refresh} />;
	}
	const after = Date.now() >= data.end;
	const accepted = data.state === "accepted";
	return (
		<>
			{ dialog }
			<div className="hb-between">
				<span className="hb-chip">
					<Ticket />
					Pass découverte
				</span>
				{ pass &&
					<button className="text-teal min-h-11 font-semibold" disabled={busy} onClick={refresh}>
						Actualiser
					</button> }
			</div>
			<div className="hb-list">
				<strong className="text-teal">{ data.club }</strong>
				<h1 className="text-2xl font-bold">{ data.name }</h1>
				<strong>
					{ practices[data.activity] } · { dateLabel(data.start) }
				</strong>
				<small>Fin prévue le { dateLabel(data.end) }</small>
			</div>
			{ data.rules &&
				<div className="hb-item">
					<strong>Règles de la sortie</strong>
					<p className="whitespace-pre-line">{ data.rules }</p>
				</div> }
			{ !pass ?
				<form
					className="hb-stack"
					onSubmit={(e) => {
						e.preventDefault();
						const f = new FormData(e.currentTarget);
						void call("request", {
							name: String(f.get("name")).trim(),
							email: String(f.get("email")).trim(),
						});
					}}
				>
					<p>
						Le responsable recevra votre nom et votre e-mail. Après validation, votre pass donne accès au programme de
						cette seule sortie jusqu’à sa fin.
					</p>
					<Field name="Votre nom">
						<input required name="name" autoComplete="name" maxLength={60} />
					</Field>
					<Field name="E-mail">
						<input required name="email" type="email" autoComplete="email" />
					</Field>
					<Button type="submit" loading={busy} disabled={after}>
						Demander une place
					</Button>
				</form> :
				<>
					<div className="hb-item" data-active={accepted}>
						<strong className="hb-row">
							{ accepted ? <CircleCheck size={18} /> : <Clock3 size={18} /> }
							{ accepted ? after ? "Sortie terminée" : "Place confirmée" : "En attente de validation" }
						</strong>
						{ accepted && !after && data.program && <p className="whitespace-pre-line">{ data.program }</p> }
						<small>
							Conservez ce lien personnel sans le partager. Il permet de suivre votre demande et de donner votre avis
							pendant 30 jours après la sortie.
						</small>
						<Button
							tone="secondary"
							onClick={async () => {
								try {
									await navigator.clipboard.writeText(location.href);
									toast.success("Lien privé copié");
								} catch {
									toast.info("Copiez l’adresse affichée dans le navigateur.");
								}
							}}
						>
							Copier mon lien privé
						</Button>
					</div>
					{ accepted && after ?
						<>
							<form
								className="hb-stack"
								onSubmit={(e) => {
									e.preventDefault();
									const f = new FormData(e.currentTarget);
									void call("feedback", {
										feedback: String(f.get("feedback")).trim(),
										contact: f.has("contact"),
									});
								}}
							>
								<h2>Mon retour</h2>
								<Field name="Comment s’est passée la sortie ?">
									<textarea required name="feedback" rows={3} maxLength={500} defaultValue={data.feedback ?? ""} />
								</Field>
								<label>
									<input name="contact" type="checkbox" defaultChecked={data.contact} />
									Le club peut me recontacter.
								</label>
								<Button type="submit" loading={busy}>
									Envoyer mon retour privé
								</Button>
							</form>
							{ data.membership === "none" && !data.attended ?
								<small>Demandez au responsable de pointer votre présence pour pouvoir adhérer.</small> :
								data.membership === "none" ?
									<Button
										tone="secondary"
										disabled={busy}
										onClick={async () => {
											if (
												await ask({
													title: "Demander à adhérer ?",
													description:
														"Le bureau recevra votre nom et votre e-mail. Après accord, votre participation sera conservée sur votre profil.",
													action: "Demander à adhérer",
												})
											) {
												void call("membership");
											}
										}}
									>
										Demander à adhérer
									</Button> :
									data.membership === "approved" ?
										<div className="hb-list">
											<h2>Adhésion acceptée</h2>
											<p>
												Rattachez cette participation au compte du club qui utilise la même adresse e-mail ou créez votre
												profil avec cette adresse.
											</p>
											{ user &&
										<Button disabled={busy} onClick={() => call("link")}>
											Rattacher à { user.username } · { user.association.name }
										</Button> }
											<Join pass={pass} destination="/balades" signedIn={refresh} />
										</div> :
										<p>
											{ data.membership === "requested" ?
												"Demande d’adhésion en attente" :
												"Le club a refusé la demande d’adhésion." }
										</p> }
							<details>
								<summary>Voir une autre date</summary>
								<div className="hb-list">
									{ !data.others.length && <small>Aucune autre sortie ouverte aux invités actuellement.</small> }
									{ data.others.map(r =>
										<Link className="hb-item" key={r.link} to={`/discovery#discovery=${encodeURIComponent(r.link)}`}>
											{ r.name } · { practices[r.activity] } · { dateLabel(r.start) }
										</Link>) }
								</div>
							</details>
						</> :
						!after &&
							<button
								className="min-h-11 text-red"
								disabled={busy}
								onClick={async () => {
									if (
										await ask({
											title: "Retirer ma demande ?",
											description: "Vous perdrez votre place et votre accès à la sortie.",
											action: "Retirer",
											danger: true,
										})
									) {
										void call("withdraw");
									}
								}}
							>
								Retirer ma demande
							</button> }
				</> }
		</>
	);
}

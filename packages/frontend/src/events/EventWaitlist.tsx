import {
	useEffect, useState,
} from "preact/hooks";
import { toast } from "react-toastify";
import { Button } from "../components/Button/Button.tsx";
import {
	api, useApi,
} from "../utils/useApi.ts";
import { useEventDecision } from "./EventDecision.tsx";

interface Request {
	id: number;
	name: string;
	pilot?: string;
	deadline?: number;
	position: number;
	priority: boolean;
}

interface Capacity {
	manager: boolean;
	joined: boolean;
	canOfferSeat: boolean;
	seatOpen: boolean;
	pilots: Record<string, string>;
	mine?: Request;
	now: number;
	registered: number;
	motorcycles: number;
	held: number;
	heldBikes: number;
	waiting: number;
	people?: number;
	bikes?: number;
	minutes: number;
	start: number;
	version: number;
	queue: Request[];
}

export function EventWaitlist({
	id,
	refresh,
	scheduled, owner, moto, participantView = false,
	onChange,
}: {
	id: number;
	refresh: boolean;
	scheduled: boolean;
	owner: boolean;
	moto: boolean;
	participantView?: boolean;
	onChange: () => void;
}) {
	const path = `/events/${id}/waitlist`;
	const [tick, reload] = useState(0);
	const [pilot, setPilot] = useState("");
	const [busy, setBusy] = useState(false);
	const {
		ask, dialog,
	} = useEventDecision();
	const {
		data, status,
	} = useApi<Capacity>(path, [
		id,
		refresh,
		tick,
	]);
	useEffect(() => {
		if (!scheduled) { return; }
		const update=() => { if (!document.hidden) { reload(n => n+1); } };
		const timer=setInterval(update, 60000);
		document.addEventListener("visibilitychange", update);
		return () => {
			clearInterval(timer);
			document.removeEventListener("visibilitychange", update);
		};
	}, [scheduled]);
	if (!data) {
		return status === 0 ? null :
			<Button tone={"secondary"} onClick={() => reload(t => t + 1)}>
				Réessayer la liste d’attente
			</Button>;
	}
	const { mine } = data;
	const full =
		data.people != null && data.registered + data.held >= data.people ||
		!pilot && data.bikes != null && data.motorcycles + data.heldBikes >= data.bikes;
	async function participate(leave = false) {
		if (
			busy ||
			leave &&
				!await ask({
					title: "Quitter la sortie ?",
					description: "Votre place pourra être attribuée à une autre personne.",
					action: "Quitter",
					danger: true,
				})
		) { return; }
		setBusy(true);
		try {
			const query = mine?.deadline ? `?offer=${ mine.id}` : pilot ? `?pilot=${ pilot}` : "";
			const res = await api(`/events/${ id }/participations${ leave ? "" : query}`, { method: leave ? "DELETE" : "POST" });
			if (res.status === 201 || res.status === 200) {
				toast.success(leave ? "Inscription annulée" : "Inscription confirmée");
				onChange();
			} else { toast.error(res.message || "Impossible de modifier l’inscription. Vérifiez les places disponibles."); }
		} finally {
			setBusy(false);
			reload(t => t + 1);
		}
	}
	async function save(body: Record<string, unknown>) {
		if (busy) {
			return;
		}
		setBusy(true);
		try {
			const result = await api<Capacity>(path, {
				method: "POST",
				body,
			});
			if (result.status === 200) {
				toast.success("Inscriptions mises à jour");
			} else {
				toast.error(result.message ?? "Modification impossible. Actualisez la liste.");
			}
		} catch {
			toast.error("Connexion interrompue. Vérifiez la liste avant de réessayer.");
		} finally {
			reload(t => t + 1);
			setBusy(false);
		}
	}
	async function remove(row: Request) {
		if (
			await ask({
				title: `Retirer ${row.name} de la liste ?`,
				description: "Sa place éventuelle sera proposée à la prochaine personne compatible.",
				action: "Retirer",
				danger: true,
			})
		) {
			await save({
				action: "remove",
				request: row.id,
			});
		}
	}
	return (
		<>
			{ scheduled && data.now < data.start &&
				<div className="hb-stack mb-4">
					<div className="hb-item">
						<div className="hb-between">
							<strong>
								{ data.joined ? "Vous participez" : mine ? "Votre demande" : "Participer à la sortie" }
							</strong>
							<button className="text-teal" disabled={busy} onClick={() => { reload(t => t + 1); onChange(); }}>
								Actualiser
							</button>
						</div>
						<div className="hb-row">
							{ data.joined ?
								<>
									{ moto && data.canOfferSeat &&
										<Button
											disabled={busy}
											tone="secondary"
											onClick={() => save({
												action: "seat",
												open: !data.seatOpen,
											})}
										>
											{ data.seatOpen ? "Fermer ma selle aux inscriptions directes" : "Ouvrir ma selle aux inscriptions directes" }
										</Button> }
									{ !owner &&
										<Button tone="secondary" disabled={busy} onClick={() => participate(true)}>
											Quitter la sortie
										</Button> }
								</> :
								mine ?
									<>
										<span>
											{ mine.deadline ?
												`Place réservée jusqu’au ${ new Date(mine.deadline).toLocaleString("fr-FR")}` :
												`En attente · rang ${ mine.position}` }
											{ mine.pilot && ` · avec ${ mine.pilot}` }
										</span>
										{ mine.deadline &&
										<Button disabled={busy} onClick={() => participate()}>
											Confirmer ma place
										</Button> }
										<Button
											tone="secondary"
											disabled={busy}
											onClick={async () => {
												if (
													await ask({
														title: "Retirer votre demande ?",
														description: "Vous perdrez votre rang et toute réservation en cours.",
														action: "Retirer",
														danger: true,
													})
												) {
													void save({
														action: "withdraw",
														request: mine.id,
													});
												}
											}}
										>
											{ mine.deadline?"Décliner":"Retirer ma demande" }
										</Button>
									</> :
									<>
										{ moto && Object.keys(data.pilots).length > 0 &&
										<select
											aria-label="Équipage"
											className="ui-control p-2"
											value={pilot}
											onChange={e => setPilot(e.currentTarget.value)}
										>
											<option value="">Avec ma moto</option>
											{ Object.entries(data.pilots).map(([key, name]) =>
												<option key={key} value={key}>
													Passager de { name }
												</option>) }
										</select> }
										<Button
											disabled={busy || !!pilot && !data.pilots[pilot]}
											onClick={() =>
												full ? save({
													action: "queue",
													pilot: Number(pilot) || undefined,
												}) : participate()}
										>
											{ full ? "Rejoindre la liste d’attente" : "M’inscrire" }
										</Button>
									</> }
						</div>
					</div>
				</div> }
			{ data.manager && !participantView &&
				<details className={"rounded-2xl border border-surface-2 mb-4"}>
					<summary className={"p-4 font-semibold cursor-pointer"}>
						Capacité et liste d’attente · { data.waiting } en attente
					</summary>
					<div className={"grid gap-4 px-4 pb-4"}>
						<div className={"flex items-center flex-wrap gap-3 text-teal font-semibold"}>
							<span>
								{ data.registered } inscrit{ data.registered > 1 ? "s" : "" }
								{ data.people && ` sur ${data.people}` }
							</span>
							<span>
								{ data.motorcycles } moto{ data.motorcycles > 1 ? "s" : "" }
								{ data.bikes && ` sur ${data.bikes}` }
							</span>
							<Button tone={"secondary"} disabled={busy} onClick={() => reload(t => t + 1)}>
								Actualiser
							</Button>
						</div>
						{ data.held > 0 &&
							<p className={"text-sm"}>
								En attente de confirmation · { data.held } pers. · { data.heldBikes }{ " " }
								{ data.heldBikes > 1 ? "motos" : "moto" }
							</p> }
						<form
							key={data.version}
							className={"grid gap-3"}
							onSubmit={(e) => {
								e.preventDefault();
								const fields = new FormData(e.currentTarget);
								void save({
									action: "limits",
									version: data.version,
									people: fields.get("people") ? Number(fields.get("people")) : null,
									bikes: fields.get("bikes") ? Number(fields.get("bikes")) : null,
									minutes: Number(fields.get("minutes")),
								});
							}}
						>
							<div className={"grid gap-3 sm:grid-cols-3"}>
								{ (
									[
										["people", "Personnes maximum"],
										["bikes", "Motos maximum"],
										["minutes", "Délai de réponse (min)"],
									] as const
								).map(([field, label]) =>
									<label key={field} className={"grid min-w-0 gap-1 text-sm font-medium"}>
										{ label }
										<input
											name={field}
											type={"number"}
											required={field === "minutes"}
											min={field === "minutes" ? 5 : 1}
											max={field === "minutes" ? 1440 : 10000}
											defaultValue={data[field] ?? ""}
											placeholder={"Sans limite"}
											className={"min-w-0 rounded-xl border border-surface-2 bg-base px-3 py-2"}
										/>
									</label>) }
							</div>
							<p className={"text-sm text-subtext-0"}>
								Laissez une limite vide pour la désactiver. Les passagers ne prennent aucune moto supplémentaire.
								Les propositions expirent au plus tard au départ, avec un rappel avant la fin du délai.
							</p>
							<Button className={"justify-self-start"} type={"submit"} loading={busy}>
								Enregistrer les limites
							</Button>
						</form>
						{ data.queue.length > 0 &&
							<p className={"text-sm text-subtext-0"}>
								Les places vont aux premières demandes compatibles. Donner la priorité conserve les propositions en
								cours.
							</p> }
						{ data.queue.map(row =>
							<div key={row.id} className={"flex flex-wrap gap-2 items-center border-t border-surface-2 pt-3"}>
								<div className={"flex-1 min-w-36 break-words"}>
									<strong>{ row.name }</strong> · { row.pilot ? `Avec ${row.pilot}` : "Pilote" }
									<p className={"text-sm text-teal"}>
										{ row.deadline ?
											`Réservée jusqu’au ${new Date(row.deadline).toLocaleString("fr-FR", {
												dateStyle: "short",
												timeStyle: "short",
											})}` :
											row.priority ?
												"Prioritaire" :
												`Rang ${row.position}` }
									</p>
								</div>
								{ (row.deadline ? row.deadline < data.start : !row.priority) &&
									<Button
										tone={"secondary"}
										disabled={busy}
										onClick={() =>
											save({
												action: row.deadline ? "extend" : "first",
												request: row.id,
											})}
									>
										{ row.deadline ? "Prolonger" : "Donner la priorité" }
									</Button> }
								<Button tone={"danger"} disabled={busy} onClick={() => remove(row)}>
									Retirer
								</Button>
							</div>) }
					</div>
				</details> }{ " " }
			{ dialog }
		</>
	);
}

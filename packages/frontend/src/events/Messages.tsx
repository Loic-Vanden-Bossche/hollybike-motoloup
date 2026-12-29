import { useState } from "preact/hooks";
import {
	Bell, BellOff, Check, Megaphone, MessageSquarePlus, Pin, ThumbsUp,
} from "lucide-preact";
import { toast } from "react-toastify";
import {
	dateLabel, Field,
} from "../club/shared";
import { Button } from "../components/Button/Button";
import { useEventDecision } from "./EventDecision";
import {
	BoardProps, Post, Pace, messageText, paces, readReceipts, validOptions,
} from "./board";

import {
	Branch, label,
} from "./coordination/model";

type MessageProps = BoardProps & { branches?: Branch[] };
export function Messages(props: MessageProps) {
	const {
		data, busy, send,
	} = props;
	const [writing, compose] = useState(false);
	const {
		ask, dialog,
	} = useEventDecision();
	async function toggleAlerts() {
		if (!data.muted && !await ask({
			title: "Couper les alertes du groupe ?",
			description: "Vous ne recevrez plus les alertes de messages, de regroupement, d’assistance ou de plan B pour cette sortie. Les changements d’horaire restent soumis à vos préférences habituelles.",
			action: "Couper les alertes",
		})) { return; }
		await send({
			action: "mute",
			value: !data.muted,
		});
	}
	return (
		<>
			{ dialog }
			<div className="hb-row">
				{ !writing &&
					<Button onClick={() => compose(true)}><MessageSquarePlus size={17}/>Écrire un message</Button> }
				<Button
					tone="secondary"
					disabled={busy}
					onClick={toggleAlerts}
				>
					{ data.muted ?
						<><Bell size={17}/>Réactiver les alertes</> :
						<><BellOff size={17}/>Couper les alertes</> }
				</Button>
			</div>
			{ data.muted && <small>Alertes coupées pour les messages, les regroupements, l’assistance et le plan B de cette sortie.</small> }
			{ writing && <Composer {...props} close={() => compose(false)}/> }
			{ !data.posts.length && <p role="status">Aucun message pour cette sortie. Lancez la discussion entre inscrits.</p> }
			{ data.posts.map(post => <Message key={post.id} post={post} {...props}/>) }
		</>
	);
}

function Composer({
	me, busy, send, close, branches,
}: MessageProps & { close: () => void }) {
	const [kind, setKind] = useState("message");
	const [audience, target] = useState("");
	const branchId = audience.startsWith("branch:") ? Number(audience.slice(7)) : undefined;
	const pace = branchId ? undefined : audience as Pace | "";
	const stale = !!branchId && !branches?.some(b => b.id === branchId);
	const [required, requireRead] = useState(false);
	const [pinned, pin] = useState(false);
	const [options, setOptions] = useState<string[]>([]);
	const [note, write] = useState("");
	const [from, setFrom] = useState("");
	const [to, setTo] = useState("");
	const announce = me.organizer && kind !== "message";
	const change = announce && kind === "meeting";
	const text = messageText(note, change ? {
		from,
		to,
	} : undefined);
	const valid = validOptions(options);
	return (
		<form
			className="hb-item"
			onSubmit={async (e) => {
				e.preventDefault();
				if (!text || text.length > 1000 || !valid || stale) { return; }
				if (await send({
					action: "post",
					text,
					pace: me.organizer && pace ? pace : undefined,
					branch: me.organizer ? branchId : undefined,
					announcement: announce,
					required: announce && required,
					pinned: me.organizer && pinned,
					options: options.map(o => o.trim()),
				})) { close(); }
			}}
		>
			<fieldset disabled={busy} className="hb-list">
				{ me.organizer &&
					<div className="hb-grid">
						<Field name="Type de message">
							<select
								value={kind}
								onChange={(e) => {
									setKind(e.currentTarget.value);
									requireRead(e.currentTarget.value === "meeting");
								}}
							>
								<option value="message">Discussion</option>
								<option value="announcement">Annonce</option>
								<option value="meeting">Changement de rendez-vous</option>
							</select>
						</Field>
						<Field name="Destinataires">
							<select value={audience} onChange={e => target(e.currentTarget.value)}>
								<option value="">Tous les inscrits</option>
								{ stale && <option value={audience} disabled>Départ indisponible</option> }
								{ branches?.map(b => <option key={b.id} value={`branch:${b.id}`}>Départ { label(b) }</option>) }
								{ Object.entries(paces).map(([v, name]) => <option key={v} value={v}>{ name }</option>) }
							</select>
						</Field>
					</div> }
				{ change &&
					<>
						<Field name="Ancien rendez-vous"><input required maxLength={400} value={from} onInput={e => setFrom(e.currentTarget.value)}/></Field>
						<Field name="Nouveau rendez-vous"><input required maxLength={400} value={to} onInput={e => setTo(e.currentTarget.value)}/></Field>
					</> }
				<Field name={change ? "Précision facultative" : "Message"}>
					<textarea rows={3} required={!change} maxLength={1000} value={note} onInput={e => write(e.currentTarget.value)}/>
				</Field>
				{ text.length > 1000 && <p role="alert">Réduisez le message à 1 000 caractères. Il en contient { text.length }.</p> }
				{ me.organizer &&
					<div className="hb-row">
						<label className="flex items-center min-h-11">
							<input type="checkbox" checked={pinned} onChange={() => pin(!pinned)}/>Épingler
						</label>
						{ announce &&
							<label className="flex items-center min-h-11">
								<input type="checkbox" checked={required} onChange={() => requireRead(!required)}/>
								Demander une confirmation de lecture
							</label> }
					</div> }
				{ options.map((v, i) =>
					<Field key={i} name={`Choix ${i + 1}`}>
						<input required maxLength={80} value={v} onInput={e => setOptions(options.map((s, j) => i === j ? e.currentTarget.value : s))}/>
					</Field>) }
				{ !valid && <small>Indiquez deux à cinq choix différents de 80 caractères maximum.</small> }
				<div className="hb-row">
					{ options.length < 5 &&
						<Button type="button" tone="secondary" onClick={() => setOptions(options.length ? [...options, ""] : ["", ""])}>
							{ options.length ? "Ajouter un choix" : "Ajouter un sondage" }
						</Button> }
					{ options.length > 0 &&
						<Button type="button" tone="secondary" onClick={() => setOptions(options.length === 2 ? [] : options.slice(0, -1))}>
							{ options.length === 2 ? "Retirer le sondage" : "Retirer le dernier choix" }
						</Button> }
				</div>
				<div className="hb-row">
					<Button type="submit" disabled={!text || text.length > 1000 || !valid || stale} loading={busy}>Publier</Button>
					<Button type="button" tone="secondary" onClick={close}>Annuler</Button>
				</div>
			</fieldset>
		</form>
	);
}

function Message({
	post, data, me, busy, send, branches,
}: MessageProps & { post: Post }) {
	const {
		ask, dialog,
	} = useEventDecision();
	const [editing, edit] = useState<{
		text: string;
		version: number
	}>();
	const own = me.id === post.author;
	const canEdit = own && (me.organizer || !post.pace && !post.announcement);
	const branch = branches?.find(b => b.id === post.branch);
	const canReact = (!post.pace || post.pace === me.pace) && (post.branch == null || post.branch === me.branch);
	const liked = post.likes.includes(me.id);
	const {
		total, missing, canConfirm,
	} = readReceipts(post, data.group);
	const ref = {
		id: post.id,
		version: post.version,
	};
	const remove = async () => {
		if (await ask({
			title: "Supprimer ce message ?",
			description: post.text,
			action: "Supprimer",
			danger: true,
		})) {
			await send({
				...ref,
				action: "delete",
			});
		}
	};
	return (
		<article className="hb-item" data-active={post.pinned || canConfirm}>
			{ dialog }
			<div className="hb-between">
				<strong>{ post.name }</strong>
				<small>{ dateLabel(post.at) }{ post.version > 1 && ` · version ${post.version}` }</small>
			</div>
			{ (post.pinned || post.announcement || post.pace || post.branch) &&
				<div className="hb-row">
					{ post.pinned && <span className="hb-chip"><Pin/>Épinglé</span> }
					{ post.announcement && <span className="hb-chip"><Megaphone/>Annonce</span> }
					{ post.branch && <span className="hb-chip">Départ { branch ? label(branch) : "du groupe" }</span> }
					{ post.pace && <span className="hb-chip">Rythme { paces[post.pace] }</span> }
				</div> }
			<p className="whitespace-pre-wrap">{ post.text }</p>
			{ canEdit && editing &&
				<form
					className="hb-list"
					onSubmit={async (e) => {
						e.preventDefault();
						if (editing.version === post.version && editing.text.trim() && await send({
							action: "edit",
							id: post.id,
							version: editing.version,
							text: editing.text.trim(),
						})) { edit(undefined); }
					}}
				>
					<Field name="Modifier le message">
						<textarea
							rows={3} value={editing.text} required maxLength={1000} disabled={busy}
							onInput={e => edit({
								...editing,
								text: e.currentTarget.value,
							})}
						/>
					</Field>
					{ editing.version !== post.version ?
						<p role="alert">Le message a changé. Annulez puis rouvrez la dernière version pour la modifier.</p> :
						post.required && <small>Les destinataires devront confirmer à nouveau la lecture de cette version.</small> }
					<div className="hb-row">
						<Button type="submit" loading={busy} disabled={editing.version !== post.version || !editing.text.trim() || editing.text.trim() === post.text}>Enregistrer</Button>
						<Button type="button" tone="secondary" disabled={busy} onClick={() => edit(undefined)}>Annuler</Button>
					</div>
				</form> }
			{ post.options.map((option, i) =>
				<button
					key={i} aria-pressed={i === post.choice} className="hb-item !p-3" disabled={busy || !canReact}
					onClick={() => send({
						...ref,
						action: "vote",
						choice: i,
					})}
				>
					<span className="hb-between">
						<span>{ i === post.choice && <Check className="inline text-teal" size={17}/> }{ option }</span>
						<b>{ post.votes[i] } vote{ post.votes[i] > 1 && "s" }</b>
					</span>
				</button>) }
			{ canReact && post.choice != null && post.choice >= 0 &&
				<Button
					tone="secondary" disabled={busy}
					onClick={() => send({
						...ref,
						action: "vote",
						choice: -1,
					})}
				>Retirer mon vote
				</Button> }
			{ canConfirm &&
				<Button
					disabled={busy}
					onClick={() => send({
						...ref,
						action: "confirm",
					})}
				>Confirmer ma lecture
				</Button> }
			{ post.required && post.confirmed.includes(me.id) && <strong className="text-teal">Lecture confirmée</strong> }
			{ me.organizer && post.required &&
				<details>
					<summary>Lectures confirmées · { total - missing.length }/{ total }</summary>
					{ missing.length > 0 ?
						<div className="hb-list">
							<p>En attente · { missing.map(m => m.name).join(", ") }</p>
							<small>Une relance toutes les 15 minutes. Les membres qui ont coupé les alertes ne la recevront pas.</small>
							<Button
								tone="secondary" disabled={busy}
								onClick={async () => {
									if (await send({
										...ref,
										action: "remind",
									})) { toast.success("Relance enregistrée"); }
								}}
							>Relancer les personnes en attente
							</Button>
						</div> :
						<p>Aucune lecture en attente.</p> }
				</details> }
			<div className="hb-row">
				<button
					className="hb-chip min-h-11" aria-pressed={liked} disabled={busy || !canReact}
					onClick={() => send({
						...ref,
						action: "like",
						value: !liked,
					})}
				>
					<ThumbsUp fill={liked ? "currentColor" : "none"}/>{ liked ? "Retirer mon j’aime" : "J’aime" } · { post.likes.length }
				</button>
				{ me.organizer &&
					<button
						className="min-h-11 text-teal font-semibold" disabled={busy}
						onClick={() => send({
							...ref,
							action: "pin",
							value: !post.pinned,
						})}
					>{ post.pinned ? "Désépingler" : "Épingler" }
					</button> }
				{ canEdit && !editing &&
					<button
						className="min-h-11 text-teal font-semibold" disabled={busy}
						onClick={() => edit({
							text: post.text,
							version: post.version,
						})}
					>Modifier
					</button> }
				{ (own || me.organizer) && <button className="min-h-11 text-red font-semibold" disabled={busy} onClick={remove}>Supprimer</button> }
			</div>
		</article>
	);
}

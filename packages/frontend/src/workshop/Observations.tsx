import { Picture } from "../theme/Picture";
import {
	useEffect, useState,
} from "preact/hooks";
import { MapPin } from "lucide-preact";
import { Card } from "../components/Card/Card";
import { Button } from "../components/Button/Button";
import {
	practices, activities, activityOf,
} from "../club/activities";
import {
	dateLabel, Field,
} from "../club/shared";
import { apiResponseRaw } from "../utils/useApi";
import {
	Note, obstacles, coordinates, position, Send,
} from "./model";
import { Part } from "./Review";
import { Comparison } from "./Comparison";
import { LocationBox } from "./Planner";

function Attachment({
	url, media,
}: {
	url: string;
	media: "photo" | "audio"
}) {
	const [file, preview] = useState("");
	const [error, fail] = useState(false);
	useEffect(() => {
		const task = new AbortController();
		let object = "";
		apiResponseRaw(url, undefined, { signal: task.signal })
			.then(async (res) => {
				if (!res.ok) { throw Error(); }
				const blob = await res.blob();
				if (task.signal.aborted) { return; }
				object = URL.createObjectURL(blob);
				preview(object);
			})
			.catch(() => {
				if (!task.signal.aborted) { fail(true); }
			});
		return () => {
			task.abort();
			if (object) { URL.revokeObjectURL(object); }
		};
	}, [url]);
	if (error) { return <small>Fichier indisponible.</small>; }
	if (!file) { return <small>Chargement…</small>; }
	return media === "photo" ?
		<Picture className="rounded-xl w-full max-h-80 object-contain" src={file} alt="Observation du passage" /> :
		<audio className="w-full" controls src={file} />;
}
function Kind({
	value, choose,
}: {
	value: Note["kind"];
	choose: (v: Note["kind"]) => void
}) {
	return (
		<Field name="Type de constat">
			<select value={value} onChange={e => choose(e.currentTarget.value as Note["kind"])}>
				{ Object.entries(obstacles).map(([v, n]) =>
					<option key={v} value={v}>
						{ n }
					</option>) }
			</select>
		</Field>
	);
}
function Item({
	note,
	path,
	send,
	busy,
	allowed,
	onSelect,
}: {
	note: Note;
	path: string;
	send: Send;
	busy: boolean;
	allowed: boolean;
	onSelect: () => void;
}) {
	const [open, edit] = useState(false);
	const [kind, set] = useState(note.kind);
	const [text, change] = useState(note.text);
	const [resolved, resolve] = useState(note.resolved);
	const [show, load] = useState(false);
	const expired = Date.now() >= note.expires;
	return (
		<div className="hb-item">
			<div className="hb-between">
				<strong>
					{ obstacles[note.kind] } · { practices[note.activity] }
				</strong>
				<span className={expired && !note.resolved ? "text-yellow font-bold" : "hb-chip"}>
					{ note.resolved ?
						"Résolu" :
						expired ?
							"À revérifier" :
							`À vérifier avant le ${dateLabel(note.expires, false)}` }
				</span>
			</div>
			<p>{ note.text }</p>
			<small>
				{ note.source === "terrain" ? "Terrain" : "Club" } · { note.author } · { dateLabel(note.at) }
				{ note.step == null ? " · Toute la sortie" : "" }
			</small>
			{ note.point &&
				<button className="hb-row text-teal" onClick={onSelect}>
					<MapPin size={16} />
					{ position(note.point) }
				</button> }
			{ note.media &&
				(show ?
					<Attachment url={`${path}/media/${note.id}`} media={note.media} /> :
					<Button tone="secondary" onClick={() => load(true)}>
						{ note.media === "photo" ? "Voir la photo" : "Écouter le mémo" }
					</Button>
				) }
			{ allowed &&
				<Button tone="secondary" onClick={() => edit(!open)}>
					{ open ? "Annuler" : "Actualiser l’observation" }
				</Button> }
			{ open &&
				<form
					className="hb-list"
					onSubmit={async (e) => {
						e.preventDefault();
						if (
							await send({
								action: "update",
								id: note.id,
								revision: note.revision,
								kind,
								text: text.trim(),
								resolved,
							})
						) { edit(false); }
					}}
				>
					<Kind value={kind} choose={set} />
					<Field name="Mise à jour">
						<textarea
							value={text}
							maxLength={600}
							required={!note.media}
							onInput={e => change(e.currentTarget.value)}
						/>
					</Field>
					<label>
						<input type="checkbox" checked={resolved} onChange={e => resolve(e.currentTarget.checked)} />
						Obstacle résolu
					</label>
					<Button type="submit" loading={busy} disabled={!text.trim() && !note.media}>
						Confirmer le constat
					</Button>
				</form> }
		</div>
	);
}
export function Observations({
	view, step, path, send, busy,
}: Part) {
	const [kind, pick] = useState<Note["kind"]>("mud");
	const [activity, set] = useState(step.activity);
	const [text, change] = useState("");
	const [where, mark] = useState("");
	const [selected, select] = useState<number[]>();
	const point = coordinates(where);
	const notes = view.notes.filter(n => n.step == null || n.step === step.id);
	const allowed = view.phase !== "Cancelled";
	return (
		<div className="hb-split">
			<Card className="hb-stack">
				<h2>État des chemins</h2>
				<p>Un constat décrit le terrain à une date donnée. Même résolu, il ne vaut pas autorisation de passage.</p>
				{ allowed &&
					<form
						className="hb-list"
						onSubmit={async (e) => {
							e.preventDefault();
							if (await send({
								action: "observe",
								step: step.id,
								kind,
								activity,
								text: text.trim(),
								point,
							})) {
								change("");
								mark("");
								select(point);
							}
						}}
					>
						<Kind value={kind} choose={pick} />
						<Field name="Pratique concernée">
							<select value={activity} onChange={e => set(activityOf(e.currentTarget.value))}>
								{ activities.map(a =>
									<option key={a} value={a}>
										{ practices[a] }
									</option>) }
							</select>
						</Field>
						<Field name="Observation">
							<textarea maxLength={600} required value={text} onInput={e => change(e.currentTarget.value)} />
						</Field>
						<LocationBox label="Latitude, longitude (facultatif)" value={where} set={mark} required={false} />
						<small>Vous pouvez aussi cliquer sur la carte pour situer le passage.</small>
						<Button type="submit" loading={busy} disabled={!text.trim() || !!where && !point}>
							Ajouter une observation
						</Button>
					</form> }
			</Card>
			<Card className="hb-stack">
				<Comparison
					title={step.name}
					current={step.current.lines}
					places={notes.flatMap(n => n.point ? [n.point] : [])}
					focus={point ?? selected}
					onPick={allowed ? p => mark(position(p)) : undefined}
				/>
				{ !notes.length && <p>Aucun constat pour cette étape.</p> }
				{ notes.map(n =>
					<Item
						key={`${n.id}-${n.revision}`}
						note={n}
						path={path}
						send={send}
						busy={busy}
						allowed={allowed}
						onSelect={() => {
							mark("");
							select(n.point!);
						}}
					/>) }
			</Card>
		</div>
	);
}

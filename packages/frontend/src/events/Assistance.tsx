import {
	useEffect, useRef, useState,
} from "preact/hooks";
import {
	LocateFixed, MapPin, TriangleAlert,
} from "lucide-preact";
import { toast } from "react-toastify";
import {
	dateLabel, Field,
} from "../club/shared";
import { Button } from "../components/Button/Button";
import { useEventDecision } from "./EventDecision";
import {
	BoardProps, paces,
} from "./board";
import {
	coordinates, incidentActions, Incident, incidentKinds, incidentStates, Kind, Location, pointLifetime,
} from "./incident";

export function Assistance(props: BoardProps & { current: boolean }) {
	const {
		me, data,
	} = props;
	const [stopped, setStopped] = useState(false);
	const [writing, compose] = useState(false);
	const current = data.incidents.filter(report => report.state !== "closed");
	const resolved = data.incidents.filter(report => report.state === "closed");
	const mine = current.find(report => report.member === me.id);
	useEffect(() => {
		const reset = () => { if (document.hidden) { setStopped(false); } };
		document.addEventListener("visibilitychange", reset);
		return () => document.removeEventListener("visibilitychange", reset);
	}, []);
	return (
		<>
			<div className="hb-row text-red">
				<TriangleAlert size={18}/><strong>Entraide entre membres</strong>
				<p>HollyBike ne contacte pas les secours. En cas d’urgence, appelez-les directement.</p>
			</div>
			<label className="flex items-center min-h-11 font-semibold">
				<input type="checkbox" checked={stopped} onChange={() => setStopped(!stopped)}/>Je suis à l’arrêt
			</label>
			{ !mine && (writing ?
				<Report {...props} stopped={stopped} close={() => compose(false)}/> :
				<Button disabled={!stopped} onClick={() => compose(true)}>Signaler un incident</Button>) }
			{ !current.length && <p role="status">Aucune demande d’aide en cours dans votre groupe.</p> }
			{ current.map(report =>
				<IncidentCard key={report.id} {...props} report={report} stopped={stopped}/>) }
			{ resolved.length > 0 &&
				<details>
					<summary>Incidents clôturés · { resolved.length }</summary>
					<div className="hb-list">
						{ resolved.map(report =>
							<IncidentCard key={report.id} {...props} report={report} stopped={false}/>) }
					</div>
				</details> }
		</>
	);
}

function Report({
	stopped, me, busy, send, close,
}: BoardProps & {
	stopped: boolean;
	close: () => void;
}) {
	const [kind, choose] = useState<Kind>(me.signal === "fuel" ? "fuel" : "mechanical");
	const [text, write] = useState("");
	const [point, setPoint] = useState<Location & { at: number }>();
	const [locating, wait] = useState(false);
	const [error, fail] = useState(false);
	const generation = useRef(0);
	function clear() {
		generation.current++;
		setPoint(undefined);
		fail(false);
		wait(false);
	}
	useEffect(() => {
		if (!stopped) { clear(); }
		return () => { generation.current++; };
	}, [stopped]);
	function locate() {
		if (!navigator.geolocation) { fail(true); return; }
		const request = ++generation.current;
		wait(true);
		fail(false);
		navigator.geolocation.getCurrentPosition((position) => {
			if (generation.current !== request) { return; }
			wait(false);
			setPoint({
				lat: position.coords.latitude,
				lon: position.coords.longitude,
				at: position.timestamp,
			});
		}, () => {
			if (generation.current !== request) { return; }
			wait(false);
			fail(true);
		}, {
			maximumAge: 0,
			timeout: 10000,
			enableHighAccuracy: true,
		});
	}
	return (
		<form
			className="hb-item"
			onSubmit={async (e) => {
				e.preventDefault();
				if (!stopped || locating || busy) { return; }
				if (await send({
					action: "incident",
					kind,
					text: text.trim(),
					lat: point?.lat,
					lon: point?.lon,
				})) { close(); }
			}}
		>
			<fieldset disabled={busy || !stopped} className="hb-list">
				<Field name="Type d’incident">
					<select value={kind} onChange={e => choose(e.currentTarget.value as Kind)}>
						{ Object.entries(incidentKinds).map(([v, name]) => <option key={v} value={v}>{ name }</option>) }
					</select>
				</Field>
				<Field name="Précisions utiles (facultatif)">
					<textarea rows={3} value={text} maxLength={300} onInput={e => write(e.currentTarget.value)}/>
				</Field>
				<small>Votre demande est visible par le groupe { paces[me.pace] }, les organisateurs et la personne qui vous aide.</small>
				<small>La position est facultative. Ce point unique sera partagé à l’envoi pendant deux heures au maximum. Il disparaîtra dès la clôture de la demande.</small>
				{ point && <p className="tabular-nums"><MapPin size={16} className="inline"/> { coordinates(point) } · { dateLabel(point.at) }</p> }
				{ point || locating ?
					<Button type="button" tone="secondary" onClick={clear}>
						{ point ? "Retirer la position" : "Annuler la localisation" }
					</Button> :
					<Button type="button" tone="secondary" onClick={locate}>
						<LocateFixed size={17}/>Joindre ma position
					</Button> }
				{ error && <p role="alert">Position indisponible. Vous pouvez envoyer votre demande sans coordonnées.</p> }
				<div className="hb-row">
					<Button type="submit" disabled={locating} loading={busy}>Envoyer la demande</Button>
					<Button type="button" tone="secondary" onClick={close}>Annuler</Button>
				</div>
			</fieldset>
		</form>
	);
}

function IncidentCard({
	report, stopped, me, data, busy, send, current,
}: BoardProps & {
	report: Incident;
	stopped: boolean;
	current: boolean;
}) {
	const {
		ask, dialog,
	} = useEventDecision();
	const allowed = incidentActions(me, report);
	const member = (id: number) => data.group.members.find(m => m.id === id)?.name ?? "Ancien participant";
	const update = (action: keyof typeof allowed) =>
		send({
			action,
			id: report.id,
			version: report.version,
		});
	const done = report.state === "fixed";
	const closed = report.state === "closed";
	const remaining = pointLifetime(report, data.group.now);
	const [expired, expire] = useState(false);
	useEffect(() => {
		if (!remaining) { return; }
		const timer = window.setTimeout(() => expire(true), remaining);
		return () => clearTimeout(timer);
	}, [remaining]);
	async function close() {
		if (await ask({
			title: done ? "Confirmer la résolution ?" : "Clôturer la demande ?",
			description: "La position sera retirée et les membres concernés verront la clôture.",
			action: "Clôturer",
		})) { await update("closeIncident"); }
	}
	return (
		<article className="hb-item" data-active={!closed}>
			{ dialog }
			<div className="hb-between">
				<h3>{ incidentKinds[report.kind] } · { member(report.member) }</h3>
				<span className="hb-chip">{ incidentStates[report.state] }</span>
			</div>
			<small>{ dateLabel(report.at) } · { paces[report.pace] }</small>
			{ report.text && <p className="whitespace-pre-wrap">{ report.text }</p> }
			{ report.helper != null && <strong>Aide · { member(report.helper) }</strong> }
			{ current && !expired && remaining > 0 && report.lat != null && report.lon != null &&
				<div className="hb-row">
					<span className="tabular-nums"><MapPin size={16} className="inline"/> { coordinates({
						lat: report.lat,
						lon: report.lon,
					}) }
					</span>
					<Button
						tone="secondary" disabled={!stopped}
						onClick={async () => {
							try {
								await navigator.clipboard.writeText(`${report.lat}, ${report.lon}`);
								toast.success("Coordonnées copiées");
							} catch { toast.error("Copie impossible. Sélectionnez les coordonnées affichées."); }
						}}
					>Copier les coordonnées
					</Button>
				</div> }
			{ !closed &&
				<div className="hb-row">
					{ allowed.take && <Button disabled={busy || !stopped} onClick={() => update("take")}>Je m’en occupe</Button> }
					{ allowed.fixed && <Button disabled={busy || !stopped} onClick={() => update("fixed")}>Signaler la résolution</Button> }
					{ allowed.release && <Button disabled={busy || !stopped} tone="secondary" onClick={() => update("release")}>Passer le relais</Button> }
					{ allowed.closeIncident &&
						<Button disabled={busy || !stopped} tone={done ? "primary" : "secondary"} onClick={close}>
							{ done ? "Confirmer la résolution" : "Clôturer la demande" }
						</Button> }
				</div> }
		</article>
	);
}

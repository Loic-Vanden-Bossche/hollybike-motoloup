import { useState } from "preact/hooks";
import { toast } from "react-toastify";
import {
	Clock, LocateFixed, Route as Path,
} from "lucide-preact";
import { Button } from "../components/Button/Button";
import { Card } from "../components/Card/Card";
import {
	Field, download,
} from "../club/shared";
import {
	Activity, practices, speeds, technical,
} from "../club/activities";
import { PracticePicker } from "../club/PracticePicker";
import { gpx } from "../club/routePlan";
import {
	localMinute, instant,
} from "../events/eventValues";
import { distance } from "../journey/metrics";
import { useCalculation } from "./calculate";
import { Comparison } from "./Comparison";
import { Slots } from "./Slots";
import {
	Loop,
	Place,
	Point,
	Choice,
	Result,
	budget,
	coordinates,
	duration,
	lineOf,
	position,
	time,
	draft,
} from "./model";

function NumberBox({
	label,
	value,
	min = 0,
	max,
	step = 1,
	set,
	required = false,
}: {
	label: string;
	value: string;
	min?: number;
	max: number;
	step?: number;
	set: (v: string) => void;
	required?: boolean;
}) {
	return (
		<Field name={label}>
			<input
				type="number"
				step={step}
				min={min}
				max={max}
				required={required}
				value={value}
				onInput={e => set(e.currentTarget.value)}
			/>
		</Field>
	);
}
export function LocationBox({
	label,
	value,
	set,
	required = true,
}: {
	label: string;
	value: string;
	set: (v: string) => void;
	required?: boolean;
}) {
	return (
		<div className="hb-list">
			<Field name={label}>
				<input
					placeholder="45.19, 5.73"
					required={required}
					value={value}
					onInput={e => set(e.currentTarget.value)}
				/>
			</Field>
			{ value && !coordinates(value) &&
				<small role="alert">Entrez la latitude puis la longitude en degrés décimaux.</small> }
		</div>
	);
}
export function CurrentLocation({ set }: { set: (text: string) => void }) {
	const [waiting, wait] = useState(false);
	return (
		<Button
			type="button"
			tone="secondary"
			loading={waiting}
			onClick={() => {
				if (!navigator.geolocation) {
					toast.error("Position indisponible. Saisissez les coordonnées.");
					return;
				}
				wait(true);
				navigator.geolocation.getCurrentPosition(
					({ coords }) => {
						wait(false);
						set(position([coords.longitude, coords.latitude]));
					},
					() => {
						wait(false);
						toast.error("Position indisponible. Saisissez les coordonnées.");
					},
					{ timeout: 12000 },
				);
			}}
		>
			<LocateFixed size={16} />
			Ma position
		</Button>
	);
}
function cost(n: number) {
	return n.toLocaleString("fr-FR", {
		style: "currency",
		currency: "EUR",
	});
}
function Results({
	request,
	result,
	onChoose,
	places,
}: {
	request: Loop;
	result: Result;
	places: Place[];
	onChoose?: (doc: ReturnType<typeof draft>) => void;
}) {
	const { choices } = result;
	const [index, pick] = useState(() =>
		Math.max(
			0,
			choices.findIndex(c => c.compatible),
		));
	const [weather, simulate] = useState(false);
	const choice = choices[index];
	const routes = choices.map(item => ({
		name: `Boucle ${item.name}`,
		shape: lineOf(item),
		seconds: item.seconds,
		pause: request.pause,
	}));
	const [first] = choices;
	function delta(item: Choice) {
		if (item === first) { return ""; }
		const t = Math.round((item.seconds - first.seconds) / 60);
		const h = item.ascent != null && first.ascent != null ? item.ascent - first.ascent : 0;
		return [h ? `${Math.abs(h)} m de montée en ${h > 0 ? "plus" : "moins"}` : "", t ? `${duration(Math.abs(t))} de ${t > 0 ? "plus" : "moins"}` : ""]
			.filter(Boolean)
			.join(" · ");
	}
	return (
		<Card className="hb-stack">
			<div className="hb-between">
				<h2>Comparer les boucles</h2>
				<span className="hb-chip">{ practices[request.activity] }</span>
			</div>
			{ result.issues.map(issue =>
				<p key={issue} className="text-yellow" role="status">
					{ issue }
				</p>) }
			{ !choice ?
				<p>Aucun parcours calculé. Modifiez le point de départ ou les contraintes.</p> :
				<>
					<Comparison
						current={[routes[index].shape]}
						others={routes.filter((_, i) => i !== index).map(r => r.shape)}
						places={[
							request.start,
							...request.via ?? [],
							...request.end ? [request.end] : [],
						]}
						title={routes[index].name}
						alternate="Autres boucles"
					/>
					<div className="hb-grid">
						{ choices.map((item, i) =>
							<button
								type="button"
								key={item.name}
								className="hb-item"
								aria-pressed={i === index}
								onClick={() => pick(i)}
							>
								<strong className="hb-between">
									{ item.name } · { time(item.arrival, true) }{ " " }
									<span className={item.compatible ? "text-teal" : "text-yellow"}>
										{ item.compatible ? "Compatible" : "À revoir" }
									</span>
								</strong>
								<div className="font-semibold">
									{ distance(item.meters) } · { duration(Math.ceil(item.seconds / 60)) } de route
								</div>
								{ item.spare != null &&
									<span>
										{ item.spare >= request.margin ?
											`${duration(item.spare)} de marge` :
											`${duration(request.margin - item.spare)} de marge manquante` }
									</span> }
								{ item.cost != null && <span>Carburant · { cost(item.cost) }</span> }
								{ request.activity !== "moto" &&
									<>
										<span>
											{ item.ascent == null ? "Dénivelé inconnu" : `D+ ${item.ascent} m` } ·{ " " }
											{ item.trailPercent == null ? "Pistes inconnues" : `${item.trailPercent} % de pistes` }
										</span>
										<small>
											{ item.knownPercent == null ?
												"Type de voie inconnu" :
												`${item.knownPercent} % de voies connues · ${distance(item.meters * (100 - item.knownPercent) / 100)} inconnus` }
										</small>
										{ request.tailwind &&
											<small>
												{ item.wind == null ?
													"Vent non couvert" :
													`Retour · ${Math.abs(Math.round(item.wind))} km/h ${item.wind >= 0 ? "de dos" : "de face"}` }
											</small> }
									</> }
								{ delta(item) &&
									<small>
										Par rapport à { first.name } · { delta(item) }
									</small> }
								<small>{ item.detail }</small>
								{ item.issues.map(s =>
									<span className="text-yellow" key={s}>
										{ s }
									</span>) }
							</button>) }
					</div>
					<div className="hb-row">
						{ onChoose &&
							<Button
								disabled={!choice.compatible}
								onClick={() =>
									onChoose(draft(
										request,
										choice,
										places.slice(1).map(p => p.name),
									))}
							>
								Choisir la boucle { choice.name }
							</Button> }
						<Button
							tone={onChoose ? "secondary" : "primary"}
							disabled={!choice.compatible}
							onClick={() =>
								download(
									new Blob([gpx(routes[index].shape)], { type: "application/gpx+xml" }),
									`boucle-${choice.name}.gpx`,
								)}
						>
							Exporter GPX
						</Button>
						<Button tone="secondary" onClick={() => simulate(!weather)}>
							{ weather ? "Masquer la météo" : "Comparer les créneaux" }
						</Button>
					</div>
					{ onChoose &&
						<small>
							L’éditeur recalculera les passages de la copie. Vérifiez le tracé et les pauses avant d’enregistrer.
						</small> }
					{ weather && <Slots routes={routes.slice(0, 3)} start={request.departure} /> }
				</> }
		</Card>
	);
}
export function Planner({
	activity: initial,
	start,
	departure = Date.now(),
	places = [],
	onChoose,
}: {
	activity: Activity;
	start?: Point;
	departure?: number;
	places?: Place[];
	onChoose?: (doc: ReturnType<typeof draft>) => void;
}) {
	const [activity, practice] = useState(initial);
	const [from, move] = useState(start ? position(start) : "");
	const [end, arrive] = useState("");
	const [when, leave] = useState(localMinute(new Date(departure)));
	const [deadline, limit] = useState(localMinute(new Date(departure + 10800000)));
	const [timed, schedule] = useState(!places.length);
	const [pause, stop] = useState("30");
	const [margin, spare] = useState("15");
	const [km, ride] = useState("60");
	const [profile, prefer] = useState("winding");
	const [tolls, avoidTolls] = useState(true);
	const [highways, avoidHighways] = useState(true);
	const [fuel, cap] = useState("");
	const [liters, consume] = useState("5");
	const [price, pay] = useState("1.90");
	const [kph, speed] = useState(String(speeds[initial]));
	const [climb, max] = useState("");
	const [trail, terrain] = useState("");
	const [wind, tail] = useState(false);
	const [difficulty, skill] = useState("moderate");
	const [exclusions, exclude] = useState("");
	const moto = activity === "moto";
	const first = places[0]?.point ?? coordinates(from);
	const last = coordinates(end);
	const a = instant(when)?.getTime();
	const b = timed ? instant(deadline)?.getTime() : undefined;
	const available = a && b ? budget(a, b, +pause, +margin) : null;
	const avoid = exclusions
		.split("\n")
		.filter(t => t.trim())
		.map(coordinates);
	const request: Loop = {
		start: first ?? [],
		end: last,
		departure: a ?? 0,
		deadline: b,
		activity,
		pause: +pause,
		margin: timed ? +margin : 0,
		via: places.length ? places.slice(1).map(p => p.point) : undefined,
		km: timed || places.length ? undefined : +km,
		avoid: avoid.filter((p): p is Point => !!p),
		...moto ?
			{
				profile,
				avoidHighways: highways,
				avoidTolls: tolls,
				...fuel ? {
					budget: +fuel,
					liters: +liters,
					price: +price,
				} : {},
			} :
			{
				kph: +kph,
				technical: difficulty,
				maxAscent: climb ? +climb : undefined,
				trailPercent: trail ? +trail : undefined,
				tailwind: wind,
			},
	};
	const {
		busy, error, data, calculate,
	} = useCalculation<Result>("/roadbooks/loops", JSON.stringify(request));
	const issue = timed ?
		!available ?
			"Indiquez un départ et un retour valides." :
			available.total <= 0 ?
				"Le retour doit suivre le départ. Changez la date pour rentrer le lendemain." :
				available.total > 2880 ?
					"Le retour doit avoir lieu dans les 48 heures." :
					available.available <= 0 ?
						"Les pauses et la marge occupent tout le temps disponible. Modifiez l’horaire." :
						"" :
		"";
	const disabled = !!issue || !a || !first || !!end && !last || avoid.some(p => !p) || avoid.length > 8;
	return (
		<div className="hb-split">
			<Card className="hb-stack">
				<h2 className="hb-row">
					<Path size={20} className="text-teal" />
					{ places.length ? "Relier ces lieux" : "Générer une boucle" }
				</h2>
				<form
					className="hb-stack"
					onSubmit={(e) => {
						e.preventDefault();
						if (!disabled) { void calculate(request); }
					}}
				>
					<PracticePicker
						value={activity}
						onSelect={(v) => {
							practice(v);
							speed(String(speeds[v]));
						}}
					/>
					{ places.length ?
						<small>
							Départ et retour · { places[0].name } · { places.length } lieux dans l’ordre choisi
						</small> :
						<>
							<LocationBox label="Départ · latitude, longitude" value={from} set={move} />
							<CurrentLocation set={move} />
							<details>
								<summary>Arriver ailleurs</summary>
								<LocationBox label="Arrivée · latitude, longitude" value={end} set={arrive} required={false} />
							</details>
						</> }
					<Field name="Départ">
						<input type="datetime-local" value={when} required onInput={e => leave(e.currentTarget.value)} />
					</Field>
					<label>
						<input type="checkbox" checked={timed} onChange={e => schedule(e.currentTarget.checked)} />
						Rentrer avant
					</label>
					{ timed ?
						<Field name="Date et heure limites">
							<input type="datetime-local" required value={deadline} onInput={e => limit(e.currentTarget.value)} />
						</Field> :
						!places.length &&
							<NumberBox label="Distance visée (km)" value={km} set={ride} min={2} max={500} required /> }
					<div className="grid grid-cols-2 gap-3">
						<NumberBox label="Pause (min)" value={pause} set={stop} max={720} required />
						{ timed && <NumberBox label="Marge (min)" value={margin} set={spare} max={720} required /> }
					</div>
					{ issue ?
						<p role="alert" className="text-yellow">
							{ issue }
						</p> :
						available &&
							<div className="hb-item" data-active>
								<small>
									{ duration(available.total) } disponibles − { duration(+pause) } de pause − { duration(+margin) } de
									marge
								</small>
								<strong className="hb-row text-teal">
									<Clock size={17} />
									{ duration(available.available) } de route
								</strong>
							</div> }
					<details>
						<summary>Préférences de parcours</summary>
						<div className="hb-list">
							{ moto ?
								<>
									<Field name="Style de route">
										<select value={profile} onChange={e => prefer(e.currentTarget.value)}>
											<option value="winding">Sinueux</option>
											<option value="scenic">Panoramique</option>
											<option value="fast">Rapide</option>
										</select>
									</Field>
									<label>
										<input
											type="checkbox"
											checked={highways}
											onChange={e => avoidHighways(e.currentTarget.checked)}
										/>
										Éviter les autoroutes
									</label>
									<label>
										<input type="checkbox" checked={tolls} onChange={e => avoidTolls(e.currentTarget.checked)} />
										Éviter les péages
									</label>
									<NumberBox
										label="Budget carburant maximal (€)"
										step={0.01}
										min={0.01}
										max={9999}
										value={fuel}
										set={cap}
									/>
									{ fuel &&
										<>
											<NumberBox
												label="Consommation (L/100 km)"
												step={0.1}
												min={0.1}
												max={50}
												value={liters}
												set={consume}
												required
											/>
											<NumberBox
												label="Prix (€/L)"
												step={0.001}
												min={0.01}
												max={10}
												value={price}
												set={pay}
												required
											/>
										</> }
								</> :
								<>
									<NumberBox label="Montée maximale (m)" max={20000} value={climb} set={max} />
									<NumberBox label="Part de pistes souhaitée (%)" max={100} value={trail} set={terrain} />
									<label>
										<input type="checkbox" checked={wind} onChange={e => tail(e.currentTarget.checked)} />
										Vent de dos au retour
									</label>
									<small>
										La part de pistes et le vent sont des préférences. Pour le vent, quelques points arrondis sont
										transmis à Open-Meteo.
									</small>
									<NumberBox label="Allure (km/h)" min={3} max={60} value={kph} set={speed} required />
									<Field name="Difficulté technique maximale">
										<select value={difficulty} onChange={e => skill(e.currentTarget.value)}>
											{ Object.entries(technical).map(([v, s]) =>
												<option value={v} key={v}>
													{ s }
												</option>) }
										</select>
									</Field>
								</> }
							<Field name="Zones à éviter · latitude, longitude par ligne">
								<textarea rows={2} value={exclusions} onInput={e => exclude(e.currentTarget.value)} />
							</Field>
							{ (avoid.some(p => !p) || avoid.length > 8) &&
								<small>Indiquez au plus huit coordonnées valides.</small> }
						</div>
					</details>
					<small>
						Les points de passage sont transmis au moteur de calcul { moto ? "moto" : "vélo BRouter" } du serveur.
					</small>
					<Button type="submit" disabled={disabled} loading={busy}>
						Chercher une boucle
					</Button>
				</form>
				{ error &&
					<p role="alert" className="text-red">
						{ error }
					</p> }
			</Card>
			{ data && !disabled ?
				<Results request={request} result={data} places={places} onChoose={onChoose} /> :
				<Card className="hb-stack">
					<h2>{ timed ? "Mon retour" : "Mon parcours" }</h2>
					{ a &&
						<div className="hb-between">
							<span>{ time(a, true) } · Départ</span>
							{ b && <strong>{ time(b, true) } · Limite</strong> }
						</div> }
					{ first ?
						<Comparison
							places={[
								first,
								...places.slice(1).map(p => p.point),
								...last ? [last] : [],
							]}
							title={places.length ? "Lieux sélectionnés" : "Départ"}
							onPick={(point) => {
								if (!places.length) { move(position(point)); }
							}}
						/> :
						<p>Indiquez les coordonnées du départ ou utilisez votre position pour situer la boucle.</p> }
					<small>
						{ !places.length && first ? "Sur la carte, cliquez pour déplacer le départ. " : "" }Les pauses et la marge
						restent fixées. Vous pourrez comparer le détail des trajets avant de choisir.
					</small>
				</Card> }
		</div>
	);
}

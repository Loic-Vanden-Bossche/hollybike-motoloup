import {
	useState, useEffect, useRef,
} from "preact/hooks";
import {
	ArrowDown, ArrowUp, ArrowLeft, BookmarkPlus, Lock, Share2, Trash2,
} from "lucide-preact";
import {
	Link, useLocation,
} from "react-router-dom";
import { toast } from "react-toastify";
import { usePanel } from "../portal/usePanel";
import { useUser } from "../user/useUser";
import {
	Field, Feedback,
} from "../club/shared";
import { useApi } from "../utils/useApi";
import { useEventDecision } from "../events/EventDecision";
import { Button } from "../components/Button/Button";
import { Card } from "../components/Card/Card";
import {
	Book, Collection, Place, kinds, choosePlaces, coordinates, position,
} from "./model";
import { Comparison } from "./Comparison";
import {
	CurrentLocation, LocationBox, Planner,
} from "./Planner";

function PlaceRow({ place }: { place: Place }) {
	return (
		<div className="min-w-0">
			<strong>{ place.name }</strong>
			<br />
			<small>
				{ kinds[place.kind] } · { position(place.point) }
			</small>
		</div>
	);
}
export function SharedPlaces() {
	const { hash } = useLocation();
	const token = new URLSearchParams(hash.slice(1)).get("places");
	return <ReadOnly key={token} token={token} />;
}
function ReadOnly({ token }: { token: string | null }) {
	const [tick, retry] = useState(0);
	const {
		data, status,
	} = useApi<{ places: Place[] }>("/collections/shared", [tick, token], {
		method: "POST",
		body: { token },
		anonymous: true,
		parseDates: false,
		if: !!token,
	});
	useEffect(() => {
		function refresh() {
			if (document.visibilityState === "visible") { retry(t => t + 1); }
		}
		const timer = window.setInterval(refresh, 60000);
		document.addEventListener("visibilitychange", refresh);
		return () => {
			window.clearInterval(timer);
			document.removeEventListener("visibilitychange", refresh);
		};
	}, []);
	return (
		<div className="hb-stack max-w-3xl mx-auto p-4 sm:py-12">
			<Card className="hb-stack">
				<span className="hb-chip">HollyBike</span>
				<h1 className="text-2xl font-bold">Lieux partagés</h1>
				{ !token || [
					400,
					404,
					410,
				].includes(status) ?
					<p role="status">Ce lien est incomplet ou a été retiré.</p> :
					data ?
						<>
							<Comparison title="Les lieux sélectionnés" places={data.places.map(p => p.point)} />
							{ data.places.map((place, i) =>
								<div key={i} className="hb-row">
									<span className="hb-chip">{ i + 1 }</span>
									<PlaceRow place={place} />
								</div>) }
						</> :
						<Feedback status={status} retry={() => retry(t => t + 1)} /> }
			</Card>
		</div>
	);
}
export default function Collections() {
	const { user } = useUser();
	const { state } = useLocation();
	const account = `hollybike.${user?.id}.${user?.association.id}.`;
	return <Shelf key={account} initial={state?.account === account ? state.place : undefined} />;
}
function Shelf({ initial }: { initial?: Place }) {
	const [incoming, prefill] = useState(initial);
	const panel = usePanel<Book>("/rider/collections");
	const [name, set] = useState("");
	const [id, select] = useState<number>();
	const [issued, setIssued] = useState<number>();
	if (!panel.data) { return <Feedback status={panel.status} retry={panel.refresh} />; }
	const {
		collections, token,
	} = panel.data;
	const current = collections.find(c => c.id === id) ?? collections[0];
	return (
		<div className="hb-stack hb-enter">
			<div className="hb-between">
				<Link className="hb-row text-teal" to="/garage?atlas=1">
					<ArrowLeft size={17} />
					Carte et badges
				</Link>
				<span className="hb-chip">
					<Lock />
					Privé
				</span>
			</div>
			<Card className="hb-stack">
				<h1 className="font-bold text-xl">Mes collections</h1>
				<div className="hb-tabs">
					{ collections.map(c =>
						<button key={c.id} aria-pressed={c === current} onClick={() => select(c.id)}>
							{ c.name } · { c.places.length }
						</button>) }
				</div>
				<details open={!collections.length}>
					<summary>Créer une collection</summary>
					<form
						className="hb-row items-end"
						onSubmit={async (e) => {
							e.preventDefault();
							const result = await panel.send({
								action: "save",
								name: name.trim(),
								places: [],
							});
							if (result) {
								set("");
								select(result.collections.find(c => !collections.some(old => old.id === c.id))?.id);
							}
						}}
					>
						<Field name="Nom de la collection">
							<input
								required
								maxLength={80}
								value={name}
								onInput={e => set(e.currentTarget.value)}
								placeholder="Les cols du massif"
							/>
						</Field>
						<Button type="submit" disabled={!name.trim()} loading={panel.busy}>
							Créer
						</Button>
					</form>
				</details>
			</Card>
			{ current &&
				<List
					key={current.id}
					book={current}
					incoming={incoming}
					added={() => prefill(undefined)}
					panel={panel}
					token={current.id === issued ? token : undefined}
					select={() => { select(current.id);setIssued(current.id); }}
				/> }
		</div>
	);
}
type Panel = ReturnType<typeof usePanel<Book>>;
function List({
	book,
	panel,
	select,
	incoming,
	added,
	token,
}: {
	book: Collection;
	panel: Panel;
	select: () => void;
	incoming?: Place;
	added: () => void;
	token?: string;
}) {
	const [name, set] = useState(incoming?.name ?? "");
	const [listName, rename] = useState(book.name);
	const [kind, pick] = useState<Place["kind"]>(incoming?.kind ?? "pass");
	const [where, locate] = useState(incoming ? position(incoming.point) : "");
	const [checked, check] = useState<{
		revision: number;
		indices: number[]
	}>();
	const selection = checked?.revision === book.revision ? checked.indices : [];
	useEffect(() => rename(book.name), [book.name]);
	const [mode, show] = useState<"share" | "plan">();
	const panelRef = useRef<HTMLDivElement>(null);
	const planRef = useRef<HTMLDivElement>(null);
	const linkRef = useRef<HTMLInputElement>(null);
	useEffect(() => {
		if (mode === "plan") { planRef.current?.scrollIntoView({ block: "start" }); }
		if (mode === "share") { panelRef.current?.scrollIntoView({ block: "start" }); }
	}, [mode]);
	useEffect(() => {
		if (token) { linkRef.current?.scrollIntoView({ block: "center" }); }
	}, [token]);
	const [catalog, open] = useState(false);
	const {
		ask, dialog,
	} = useEventDecision();
	const directory = useApi<{
		point: number[];
		name: string
	}[]>("/places?after=0", [], {
		if: catalog,
		parseDates: false,
	});
	const {
		id, revision, places,
	} = book;
	const chosen = choosePlaces(places, selection);
	const point = coordinates(where);
	const share = token && book.shared ? `${location.origin}/collection#places=${encodeURIComponent(token)}` : null;
	function save(items: Place[], title = book.name) {
		return panel.send({
			action: "save",
			id,
			revision,
			name: title,
			places: items,
		});
	}
	async function confirm(action: "delete" | "share" | "revoke") {
		if (
			action === "delete" &&
			!await ask({
				title: `Supprimer « ${book.name} » ?`,
				description: "Tous les points et le lien de cette collection seront retirés.",
				danger: true,
				action: "Supprimer",
			})
		) { return; }
		select();
		const result = await panel.send({
			action,
			id,
			revision,
			...action === "share" ? { selection } : {},
		});
		if (result) { show(undefined); }
	}
	async function move(i: number, direction: number) {
		const items = [...places];
		items.splice(i + direction, 0, items.splice(i, 1)[0]);
		const updated = (await save(items))?.collections.find(c => c.id === id);
		if (updated) {
			check({
				revision: updated.revision,
				indices: items.flatMap((p, index) => chosen.includes(p) ? [index] : []),
			});
		}
	}
	function toggle(i: number) {
		check({
			revision,
			indices: selection.includes(i) ? selection.filter(k => k !== i) : [...selection, i].sort((a, b) => a - b),
		});
	}
	return (
		<>
			{ dialog }
			{ book.shared &&
				<Card className="hb-stack">
					<h2>Lien de cette collection</h2>
					<p>
						Toute modification de la liste retire le lien actuel. Pour changer la sélection visible, créez un nouveau
						lien.
					</p>
					{ share &&
						<Field name="Lien à transmettre">
							<input ref={linkRef} readOnly value={share} onFocus={e => e.currentTarget.select()} />
						</Field> }
					<div className="hb-row">
						{ share &&
							<Button
								onClick={async () => {
									try {
										await navigator.clipboard.writeText(share);
										toast.success("Lien copié");
									} catch {
										toast.error("Sélectionnez le lien pour le copier.");
									}
								}}
							>
								Copier le lien
							</Button> }
						<Button tone="danger" loading={panel.busy} onClick={() => confirm("revoke")}>
							Retirer le lien
						</Button>
					</div>
				</Card> }
			<div className="hb-grid">
				<Card className="hb-stack">
					<div className="hb-between">
						<h2>{ book.name }</h2>
						<span className="hb-chip">{ chosen.length }/10 sélectionnés</span>
					</div>
					{ places.map((place, i) =>
						<div className="hb-item" key={i} data-active={selection.includes(i)}>
							<label className="hb-row">
								<input
									type="checkbox"
									disabled={panel.busy || !selection.includes(i) && selection.length >= 10}
									checked={selection.includes(i)}
									onChange={() => toggle(i)}
								/>
								<PlaceRow place={place} />
							</label>
							<div className="hb-row">
								{ [-1, 1].map(n =>
									<button
										key={n}
										className="ui-trigger p-3"
										aria-label={`${n > 0 ? "Descendre" : "Monter"} ${place.name}`}
										disabled={panel.busy || !places[i + n]}
										onClick={() => move(i, n)}
									>
										{ n > 0 ? <ArrowDown size={16} /> : <ArrowUp size={16} /> }
									</button>) }
								<button
									className="ui-trigger text-red p-3"
									aria-label={`Retirer ${place.name}`}
									disabled={panel.busy}
									onClick={async () => {
										if (await ask({
											title: `Retirer ${place.name} ?`,
											action: "Retirer",
											danger: true,
										})) { await save(places.filter((_, k) => k !== i)); }
									}}
								>
									<Trash2 size={16} />
								</button>
							</div>
						</div>) }
					{ !places.length && <p>Ajoutez un col, une voie verte ou un autre lieu à retrouver plus tard.</p> }
					<div className="hb-row">
						<Button disabled={chosen.length < 2} onClick={() => show("plan")}>
							Relier ces lieux
						</Button>
						<Button tone="secondary" disabled={!chosen.length} onClick={() => show("share")}>
							<Share2 size={16} />
							Aperçu du partage
						</Button>
					</div>
					<details>
						<summary>Gérer la collection</summary>
						<Field name="Nouveau nom">
							<input maxLength={80} value={listName} onInput={e => rename(e.currentTarget.value)} />
						</Field>
						<div className="hb-row mt-3">
							<Button
								tone="secondary"
								disabled={panel.busy || !listName.trim() || listName === book.name}
								onClick={() => save(places, listName.trim())}
							>
								Renommer
							</Button>
							<Button tone="danger" disabled={panel.busy} onClick={() => confirm("delete")}>
								Supprimer
							</Button>
						</div>
					</details>
				</Card>
				<Card className="hb-stack">
					{ mode === "share" ?
						<>
							<div ref={panelRef}><h2>Aperçu du partage</h2></div>
							<p>
								Seuls les lieux affichés ici seront accessibles à toute personne détenant ce lien. La collection et
								son nom restent privés.
							</p>
							<Comparison title="Lieux à partager" places={chosen.map(p => p.point)} />
							{ chosen.map((place, i) =>
								<div className="hb-between" key={i}>
									<PlaceRow place={place} />
									<Button tone="secondary" onClick={() => toggle(selection[i])}>
										Retirer de l’aperçu
									</Button>
								</div>) }
							<div className="hb-row">
								<Button disabled={!chosen.length} loading={panel.busy} onClick={() => confirm("share")}>
									{ book.shared ? "Remplacer le lien" : "Créer le lien" }
								</Button>
								<Button tone="secondary" onClick={() => show(undefined)}>
									Fermer
								</Button>
							</div>
						</> :
						<>
							<Comparison
								title="Lieux enregistrés"
								places={places.map(p => p.point)}
								focus={point}
								onPick={p => locate(position(p))}
							/>
							<h2 className="hb-row">
								<BookmarkPlus size={18} />
								Ajouter un lieu
							</h2>
							{ catalog ?
								<Field name="Lieux du club">
									<select
										onChange={(e) => {
											const p = directory.data?.[+e.currentTarget.value];
											if (p) {
												set(p.name.slice(0, 80));
												locate(position(p.point));
											}
										}}
									>
										<option value="-1">{ !directory.data?.length ? "Aucun lieu chargé" : "Choisir un lieu" }</option>
										{ directory.data?.map((p, i) =>
											<option key={i} value={i}>
												{ p.name }
											</option>) }
									</select>
								</Field> :
								<button className="text-teal text-left font-semibold" onClick={() => open(true)}>
									Choisir un lieu du club
								</button> }
							<form
								className="hb-list"
								onSubmit={async (e) => {
									e.preventDefault();
									if (point) {
										const result = await save([
											...places,
											{
												name: name.trim(),
												kind,
												point,
											},
										]);
										if (result) {
											added();
											set("");
											locate("");
											open(false);
											toast.success("Lieu ajouté à la collection");
										}
									}
								}}
							>
								<Field name="Nom du lieu">
									<input value={name} required maxLength={80} onInput={e => set(e.currentTarget.value)} />
								</Field>
								<Field name="Type de lieu">
									<select value={kind} onChange={e => pick(e.currentTarget.value as Place["kind"])}>
										{ Object.entries(kinds).map(([v, n]) =>
											<option key={v} value={v}>
												{ n }
											</option>) }
									</select>
								</Field>
								<LocationBox label="Latitude, longitude" value={where} set={locate} />
								<div className="hb-row">
									<CurrentLocation set={locate} />
									<Button
										type="submit"
										loading={panel.busy}
										disabled={!name.trim() || !point || places.length >= 80}
									>
										Ajouter à la collection
									</Button>
								</div>
							</form>
						</> }
				</Card>
			</div>
			{ mode === "plan" && chosen.length >= 2 && <div ref={planRef}><Planner activity="moto" places={chosen} /></div> }
		</>
	);
}

import { Picture } from "../theme/Picture";
import {
	useState, useRef, useEffect,
} from "preact/hooks";
import {
	BookOpen, ArrowUp, ArrowDown, Eye, Download, LockKeyhole,
} from "lucide-preact";
import { Button } from "../components/Button/Button";
import { Card } from "../components/Card/Card";
import {
	Field, dateLabel, download, problem,
} from "../club/shared";
import { api } from "../utils/useApi";
import { Comparison } from "../workshop/Comparison";
import {
	type Club, type Asset, type Montage, type Preview, edition, toggle, swap,
} from "./model";

const kinds = {
	photo: "Photos",
	track: "Tracés",
	credit: "Crédits",
};
const audience = "Réservé aux personnes inscrites à toutes les sorties sélectionnées.";
type Props = Club & { refresh: () => void };
export function Story(props: Props) {
	const years = [...new Set(props.board.events.filter(e => e.phase === "Finished").map(e => new Date(e.start).getFullYear()))].sort((a, b) => b - a);
	const [year, change] = useState(years[0]);
	const active = years.includes(year) ? year : years[0];
	return (
		<>
			<Card className="hb-stack">
				<div className="hb-between">
					<h2 className="hb-row">
						<BookOpen size={20} className="text-teal" />
						Récit de saison
					</h2>
					{ !!active &&
						<Field name="Édition">
							<select value={active} onChange={e => change(+e.currentTarget.value)}>
								{ years.map(y =>
									<option key={y} value={y}>
										{ y }
									</option>) }
							</select>
						</Field> }
				</div>
				<p>
					Livre HTML imprimable · { audience } Vous choisissez chaque photo, trace et crédit. Les mesures sportives et les
					ressentis sont exclus.
				</p>
				<small>
					Un retrait empêche la réutilisation de l’élément dans les prochains exports. Les fichiers déjà distribués restent
					hors du contrôle de HollyBike.
				</small>
				{ !active && <p>Revenez après une première sortie terminée avec le club.</p> }
			</Card>
			{ !!active && <Editor {...props} year={active} key={active} /> }
		</>
	);
}

function Editor({
	board, busy, send, refresh, year,
}: Props & { year: number }) {
	const events = board.events.filter(e => e.phase === "Finished" && new Date(e.start).getFullYear() === year);
	const [draft, set] = useState<Montage>({
		title: `Notre saison ${year}`,
		events: [],
		keys: [],
		challenges: [],
	});
	const [proof, preview] = useState<{
		data: Preview;
		selection: Montage;
	}>();
	const [checked, confirm] = useState(false);
	const [loading, wait] = useState(false);
	const [info, notify] = useState("");
	const controller = useRef<AbortController | null>(null);
	useEffect(() => () => controller.current?.abort(), []);
	const pending = busy || loading;
	function reset(clearMessage = true) {
		controller.current?.abort();
		wait(false);
		preview(undefined);
		confirm(false);
		if (clearMessage) { notify(""); }
	}
	function change(update: Partial<Montage>) {
		reset();
		set(edition(board, {
			...draft,
			...update,
			title: update.title ?? draft.title,
		}));
	}
	// A removed grant must not reappear in an existing selection on a later refresh.
	useEffect(() => {
		reset(false);
		set(d => ({
			...edition(board, d),
			title: d.title,
		}));
	}, [board]);
	const selection = edition(board, draft);
	const selected = selection.events.map(id => events.find(e => e.id === id)!).filter(Boolean);
	const current = board.assets.filter(a => events.some(e => e.id === a.event));
	const mine = current.filter(a => a.mine);
	const ready = !!selection.title && !!selected.length;
	const promise = proof && JSON.stringify(proof.selection) === JSON.stringify(selection) ? proof.data : undefined;
	async function render(exporting: boolean) {
		if (pending || !ready || exporting && (!checked || !promise)) {
			return;
		}
		controller.current?.abort();
		const request = new AbortController();
		controller.current = request;
		const { signal } = request;
		wait(true);
		notify("");
		if (!exporting) {
			confirm(false);
			preview(undefined);
		}
		const response = await api<Preview | { html: string }>("/season/club", {
			signal,
			method: "POST",
			parseDates: false,
			body: {
				...selection,
				action: exporting ? "export" : "preview",
				revision: exporting ? promise?.revision : undefined,
			},
		});
		if (signal.aborted) {
			return;
		}
		wait(false);
		const result = response.data;
		if (!result) {
			preview(undefined);
			confirm(false);
			if ([403, 409].includes(response.status)) {
				set(d => ({
					...d,
					keys: [],
				}));
				notify("Les accords ou les contenus ont changé. Vérifiez les éléments puis prévisualisez à nouveau.");
				refresh();
			} else {
				notify(response.status === 400 ?
					"Vérifiez votre sélection et réduisez la taille des médias. Le livre accepte 24 Mio de sources." :
					problem(response.status));
			}
			return;
		}
		if (!exporting && "revision" in result) {
			if (result.missing.length) {
				set({
					...selection,
					keys: selection.keys.filter(key => !result.missing.includes(key)),
				});
				notify("Un élément indisponible ou retiré a été exclu. Vérifiez le choix et prévisualisez à nouveau.");
			} else {
				preview({
					data: result,
					selection,
				});
			}
		} else if (exporting && "html" in result && result.html) {
			download(new Blob([result.html], { type: "text/html;charset=utf-8" }), `HollyBike-saison-${year}.html`);
			preview(undefined);
			confirm(false);
			notify("Livre téléchargé. Vérifiez les destinataires avant diffusion.");
		}
	}
	return (
		<>
			<Card className="hb-list">
				<h3 className="hb-row">
					<LockKeyhole size={17} className="text-teal" />
					Mes autorisations
				</h3>
				<p>
					Chaque accord permet aux autres inscrits de proposer cet élément dans un livre. Il reste à le sélectionner pour le
					montage.
				</p>
				{ !mine.length && <small>Vous n’avez aucun élément à autoriser pour cette édition.</small> }
				{ mine.map(a =>
					<div className="hb-item" key={a.key}>
						<div className="hb-between">
							<div className="hb-row">
								{ a.url && <Picture src={a.url} className="size-14 rounded-xl object-cover" alt={a.label} /> }
								<div>
									<strong>{ a.label }</strong>
									<br />
									<small>
										{ kinds[a.kind] } · { events.find(e => e.id === a.event)?.name } · { a.allowed ? "Autorisé" : "Non autorisé" }
									</small>
								</div>
							</div>
							<Button
								tone="secondary"
								disabled={pending}
								onClick={async () => {
									reset();
									await send({
										action: "consent",
										key: a.key,
										allowed: !a.allowed,
									});
								}}
							>
								{ a.allowed ? "Retirer l’accord" : "Autoriser cet élément" }
							</Button>
						</div>
					</div>) }
			</Card>
			<div className="hb-split">
				<Card className="hb-stack">
					<h3>Chapitres · { selected.length } sur 12</h3>
					<Field name="Titre du livre">
						<input
							maxLength={100}
							value={draft.title}
							onInput={(e) => {
								reset();
								set({
									...draft,
									title: e.currentTarget.value,
								});
							}}
						/>
					</Field>
					{ events.map((e) => {
						const i = selection.events.indexOf(e.id);
						return (
							<label key={e.id} className="hb-item cursor-pointer" data-active={i !== -1}>
								<span className="hb-row">
									<input
										type="checkbox"
										checked={i !== -1}
										disabled={pending || i === -1 && selected.length >= 12}
										onChange={() => change({ events: toggle(selection.events, e.id) })}
									/>
									{ e.name }
								</span>
								<small>{ dateLabel(e.start, false) }</small>
							</label>
						);
					}) }
					{ !!board.challenges.length &&
						<>
							<h3>Défis du club</h3>
							<small>Seuls les titres et les totaux du club seront intégrés.</small>
							{ board.challenges.map(c =>
								<label key={c.id} className="hb-row">
									<input
										type="checkbox"
										checked={selection.challenges.includes(c.id)}
										disabled={pending || !selection.challenges.includes(c.id) && selection.challenges.length >= 12}
										onChange={() => change({ challenges: toggle(selection.challenges, c.id) })}
									/>
									{ c.title } · { c.progress } sur { c.target }
								</label>) }
						</> }
				</Card>
				<Card className="hb-stack">
					<h3>Montage du livre · { selection.keys.length } élément{ selection.keys.length > 1 ? "s" : "" } sur 32</h3>
					{ !selected.length && <p>Cochez les sorties terminées à inclure dans l’ordre souhaité.</p> }
					{ selected.map((e, i) =>
						<div key={e.id} className="hb-item">
							<div className="hb-between">
								<strong>
									{ i + 1 }. { e.name }
								</strong>
								<div className="hb-row">
									<button
										className="ui-trigger p-3"
										disabled={pending || i === 0}
										aria-label="Monter le chapitre"
										onClick={() => change({ events: swap(selection.events, i, -1) })}
									>
										<ArrowUp size={15} />
									</button>
									<button
										className="ui-trigger p-3"
										disabled={pending || i + 1 === selected.length}
										aria-label="Descendre le chapitre"
										onClick={() => change({ events: swap(selection.events, i, 1) })}
									>
										<ArrowDown size={15} />
									</button>
								</div>
							</div>
							{ Object.entries(kinds).map(([k, label]) => {
								const options = current.filter(a => a.kind === k && a.event === e.id && a.allowed);
								return (
									<fieldset className="hb-list" key={k}>
										<legend className="sport-kicker mb-2">{ label }</legend>
										{ !options.length && <small>Aucun élément autorisé</small> }
										{ options.map(a =>
											<label className="hb-row cursor-pointer" key={a.key}>
												<input
													type="checkbox"
													checked={selection.keys.includes(a.key)}
													disabled={pending || !selection.keys.includes(a.key) && selection.keys.length >= 32}
													onChange={() => change({ keys: toggle(selection.keys, a.key) })}
												/>
												{ a.url && <Picture src={a.url} className="size-12 object-cover rounded-xl" alt={a.label} /> }
												{ a.label }
											</label>) }
									</fieldset>
								);
							}) }
						</div>) }
					<Button disabled={!ready || pending} onClick={() => render(false)}>
						<Eye size={16} />
						Prévisualiser le montage
					</Button>
					{ loading && <p role="status">Vérification des accords et des médias…</p> }
				</Card>
			</div>
			{ info &&
				<div className="hb-item text-yellow" role="status">
					{ info }
				</div> }
			{ promise &&
				<Card className="hb-stack">
					<div className="hb-between">
						<div className="sport-kicker">Aperçu du livre</div>
						<span className="hb-chip">Accords vérifiés</span>
					</div>
					<strong className="sport-metric">{ selection.title }</strong>
					<div className="sport-split">
						{ selected.map((e, i) =>
							<div className="hb-item" key={e.id}>
								<h3>
									{ i + 1 }. { e.name }
								</h3>
								<small>{ dateLabel(e.start, false) }</small>
								{ promise.assets
									.filter(a => a.event === e.id)
									.map(a =>
										<Element key={a.key} asset={a} />) }
							</div>) }
					</div>
					{ board.challenges
						.filter(c => selection.challenges.includes(c.id))
						.map(c =>
							<div className="hb-item" key={c.id}>
								{ c.title } · { c.progress } sur { c.target }
							</div>) }
					<p>Livre HTML imprimable · { audience } Un fichier déjà envoyé ne pourra plus être retiré à distance.</p>
					<label className="hb-row">
						<input type="checkbox" checked={checked} disabled={pending} onChange={e => confirm(e.currentTarget.checked)} />
						Je valide ce montage pour les inscrits communs.
					</label>
					<Button className="justify-self-start" disabled={pending || !checked} onClick={() => render(true)}>
						<Download size={16} />
						Exporter le livre
					</Button>
				</Card> }
		</>
	);
}
function Element({ asset }: { asset: Asset }) {
	if (asset.kind === "photo" && asset.url) {
		return <Picture src={asset.url} alt={asset.label} className="rounded-2xl max-h-60 max-w-full object-cover" />;
	}
	if (asset.kind === "track" && asset.lines?.length) {
		return <Comparison still title={asset.label} current={asset.lines} />;
	}
	return (
		<p>
			{ kinds[asset.kind] } · { asset.label }
		</p>
	);
}

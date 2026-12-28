import {
	ArrowRight, BookOpen, CalendarPlus, ChevronRight, CircleCheck, Compass, Copy, House, Lightbulb,
	MapPinned, Monitor, Navigation, NotebookTabs, Printer, Search, Settings, Smartphone, Users, Wrench, X,
} from "lucide-preact";
import {
	useEffect, useLayoutEffect, useRef, useState,
} from "preact/hooks";
import {
	Link, useLocation, useParams, useSearchParams,
} from "react-router-dom";
import {
	Brand, Contours,
} from "../theme/Brand";
import { ThemePicker } from "../theme/ThemePicker";
import { EUserScope } from "../types/EUserScope";
import { useUser } from "../user/useUser";
import { useConfMode } from "../utils/useConfMode";
import {
	Article, Section, audiences, platforms, sections,
} from "./model";
import {
	articles, byId, searchArticles,
} from "./catalog";
import { Pass } from "./Pass";
import { Walkthrough } from "./Walkthrough";
import "./guide.css";

const topics = {
	debut: Compass,
	club: Users,
	organiser: CalendarPlus,
	preparer: MapPinned,
	guidage: Navigation,
	carnet: NotebookTabs,
	administration: Settings,
	gestion: BookOpen,
	outils: Wrench,
};

const keys = Object.keys(sections) as Section[];
const path = (id: string) => `/guide/${id}`;
const sectionLink = (section: Section) => `/guide?theme=${section}`;

function Meta({ item }: { item: Article }) {
	const Device = item.platform === "android" ? Smartphone : Monitor;
	return <span className="guide-meta"><Device size={15} aria-hidden="true"/>{ platforms[item.platform] } · { audiences[item.audience] }</span>;
}

function Summary({ item }: { item: Article }) {
	const { search } = useLocation();
	return (
		<Link className="guide-summary" to={path(item.id)} state={{ search }}>
			<span>
				<Meta item={item}/>
				<strong>{ item.title }</strong>
				<span>{ item.intro }</span>
			</span>
			<ChevronRight size={20} aria-hidden="true"/>
		</Link>
	);
}

function Index() {
	const [params, setParams] = useSearchParams();
	const value = params.get("q")?.slice(0, 100) ?? "";
	const topic = keys.find(key => key === params.get("theme"));
	const filter = params.get("support");
	const platform = filter === "web" || filter === "android" ? filter : undefined;
	const input = useRef<HTMLInputElement>(null);
	const results = useRef<HTMLDivElement>(null);
	const list = searchArticles(value, platform, topic);
	const searching = !!value.trim();
	const showingList = searching || !!topic;
	const heading = topic ? sections[topic] : searching ? "Résultats" : "Parcourir par thème";
	function change(query: string, device: keyof typeof platforms | "" = platform ?? "") {
		const next = new URLSearchParams();
		if (device) { next.set("support", device); }
		if (query) { next.set("q", query); }
		setParams(next, { replace: true });
	}
	function clear() {
		change("");
		input.current?.focus();
	}
	return (
		<>
			<section className="guide-hero">
				<Pass/>
				<div>
					<h1 tabIndex={-1}>Guide d’utilisation</h1>
					<p>Suivez les étapes en images, de votre première balade à la gestion du club.</p>
					<form
						role="search" onSubmit={(event) => {
							event.preventDefault();
							results.current?.querySelector<HTMLAnchorElement>("a")?.focus();
						}}
					>
						<Search size={21} aria-hidden="true"/>
						<input
							type="text" inputMode="search" enterKeyHint="search" ref={input}
							aria-label="Rechercher dans le guide" aria-controls="guide-results"
							maxLength={100} placeholder="Rechercher une fiche…" value={value}
							onInput={event => change(event.currentTarget.value)}
							onKeyDown={(event) => { if (event.key === "Escape") { clear(); } }}
						/>
						{ value && <button type="button" onClick={clear} aria-label="Effacer la recherche"><X size={20}/></button> }
					</form>
					<nav aria-label="Accès rapides">
						<Link to={path("rejoindre")}>Rejoindre un club</Link>
						<Link to={path("moto-gps")}>Guidage GPS</Link>
						<Link to={path("web-debut")}>Accès au site</Link>
					</nav>
				</div>
			</section>
			{ topic && <Link className="guide-back" to="/guide">← Tous les thèmes</Link> }
			<div className="guide-toolbar">
				<h2 tabIndex={-1}>{ heading }</h2>
				{ !topic &&
					<div role="group" aria-label="Filtrer par support">
						{ ([
							["", "Tout"],
							["android", "Android"],
							["web", "Back-office"],
						] as const).map(([key, label]) =>
							<button
								type="button" key={key} aria-pressed={key === (platform ?? "")}
								onClick={() => change(value, key)}
							>{ label }
							</button>) }
					</div> }
			</div>
			<div aria-live="polite" role="status" className={showingList ? "guide-count" : "sr-only"}>
				{ list.length } fiche{ list.length > 1 ? "s" : "" }{ searching && " · Recherche dans les titres et les étapes" }
			</div>
			<div id="guide-results" ref={results}>
				{ showingList ?
					<div className="guide-list">
						{ list.map(item => <Summary item={item} key={item.id}/>) }
						{ !list.length &&
							<div className="guide-empty">
								<h3>Aucune fiche trouvée</h3>
								<p>Essayez un seul mot, par exemple « trajet », « invitation » ou « météo ».</p>
								{ platform && <button onClick={() => change(value, "")}>Chercher sur les deux supports</button> }
								<Link to="/guide">Afficher tous les thèmes</Link>
							</div> }
					</div> :
					<div className="guide-grid">
						{ keys.map((key) => {
							const group = list.filter(item => item.section === key);
							if (!group.length) { return null; }
							const Icon = topics[key];
							return (
								<section key={key} className={`guide-topic guide-${key}`}>
									<h3>
										<Link to={sectionLink(key)}>
											<span><Icon size={22} aria-hidden="true"/></span>
											{ sections[key] }
										</Link>
									</h3>
									{ group.slice(0, 3).map(item =>
										<Link key={item.id} to={path(item.id)}>
											{ item.title }<ChevronRight size={16} aria-hidden="true"/>
										</Link>) }
									<Link className="guide-more" to={sectionLink(key)} aria-label={`Voir les ${group.length} fiches · ${sections[key]}`}>
										Voir les { group.length } fiches<ArrowRight size={16} aria-hidden="true"/>
									</Link>
								</section>
							);
						}) }
					</div> }
			</div>
		</>
	);
}

function Rich({ text }: { text: string }) {
	return <>{ text.split("**").map((part, i) => i % 2 ? <strong key={i}>{ part }</strong> : part) }</>;
}

function Share({ id }: { id: string }) {
	const [status, set] = useState<"ready" | "copied" | "manual">("ready");
	const url = new URL(path(id), window.location.origin).href;
	async function copy() {
		try {
			await navigator.clipboard.writeText(url);
			set("copied");
		} catch {
			set("manual");
		}
	}
	return (
		<div className="guide-share">
			<button onClick={copy} aria-live="polite">
				{ status === "copied" ? <><CircleCheck size={17}/>Lien copié</> : <><Copy size={17}/>Copier le lien</> }
			</button>
			<button onClick={() => window.print()}><Printer size={17}/>Imprimer</button>
			{ status === "manual" &&
				<label>Copiez ce lien
					<input type="text" readOnly value={url} onFocus={event => event.currentTarget.select()}/>
				</label> }
		</div>
	);
}

function Reader({ item }: { item: Article }) {
	const { user } = useUser();
	const { state } = useLocation();
	const results = typeof state?.search === "string" && new URLSearchParams(state.search).get("q")?.trim() ?
		state.search : undefined;
	const { onPremise } = useConfMode();
	const admin = user?.scope === EUserScope.Admin || user?.scope === EUserScope.Root;
	const allowed = item.audience === "root" ? user?.scope === EUserScope.Root && onPremise === false :
		user && (item.action?.to === "/account" || admin);
	const related = item.related?.map(id => byId.get(id)).filter((a): a is Article => !!a) ?? [];
	return (
		<>
			<nav aria-label="Fil d’Ariane" className="guide-crumb">
				<Link to="/guide"><House size={16}/>Guide</Link><ChevronRight size={14} aria-hidden="true"/>
				{ results ?
					<Link
						to={{
							pathname: "/guide",
							search: results,
						}}
					>Retour aux résultats
					</Link> :
					<Link to={sectionLink(item.section)}>{ sections[item.section] }</Link> }
			</nav>
			<div className="guide-reader">
				<article>
					<Meta item={item}/>
					<h1 tabIndex={-1}>{ item.title }</h1>
					<p><Rich text={item.intro}/></p>
					<p className="guide-key">
						<Search size={17} aria-hidden="true"/>
						Les numéros sur les images correspondent aux étapes. Sélectionnez un cadre orange pour le voir en grand.
					</p>
					<Walkthrough item={item} steps={item.steps.map(step => <Rich text={step}/>)}>
						{ item.tip &&
							<div className="guide-tip">
								<Lightbulb size={21} aria-hidden="true"/>
								<p><Rich text={item.tip}/></p>
							</div> }
					</Walkthrough>
					{ allowed && item.action &&
						<Link className="guide-cta" to={item.action.to}>{ item.action.label }<ArrowRight size={18}/></Link> }
					{ item.id === "rejoindre" &&
						<a className="guide-cta" href="https://play.google.com/store/apps/details?id=com.hollybike.hollybike">
							Ouvrir Google Play<ArrowRight size={18}/>
						</a> }
					<Share id={item.id}/>
				</article>
				<nav aria-label="À lire aussi">
					<h2>À lire aussi</h2>
					{ related.map(row => <Link key={row.id} to={path(row.id)}>{ row.title }<ChevronRight size={16} aria-hidden="true"/></Link>) }
					<Link className="guide-more" to={sectionLink(item.section)}>Toutes les fiches du thème<ArrowRight size={16}/></Link>
					<Link to="/guide"><Search size={18}/>Rechercher dans le guide</Link>
				</nav>
			</div>
		</>
	);
}

export default function Guide() {
	const { articleId } = useParams();
	const {
		pathname, search,
	} = useLocation();
	const topic = new URLSearchParams(search).get("theme");
	const { user } = useUser();
	const item = articleId ? byId.get(articleId) : undefined;
	const page = useRef<HTMLDivElement>(null);
	useEffect(() => {
		const initial = document.title;
		document.title = item ? `${item.title} · Guide HollyBike` : "Guide d’utilisation · HollyBike";
		return () => { document.title = initial; };
	}, [item]);
	useLayoutEffect(() => {
		page.current?.scrollTo(0, 0);
		// Changing a category is navigation. Typing in search must keep focus.
		if (page.current?.contains(document.activeElement) && document.activeElement?.tagName === "INPUT") { return; }
		page.current?.querySelector<HTMLElement>(topic && !articleId ? ".guide-toolbar h2" : "h1")?.focus({ preventScroll: true });
	}, [pathname, topic]);
	return (
		<div className="guide ride-canvas" ref={page}>
			<Contours/>
			<div className="guide-shell">
				<header>
					<Link to="/guide" aria-label="Accueil du guide HollyBike"><Brand/></Link>
					<ThemePicker/>
					<Link className="guide-space" to={user ? "/" : "/login"}>{ user ? "Mon espace" : "Connexion" }<ArrowRight size={16} aria-hidden="true"/></Link>
				</header>
				{ item ? <Reader item={item} key={item.id}/> : articleId ?
					<div className="guide-empty">
						<h1 tabIndex={-1}>Fiche introuvable</h1>
						<p>Ce lien ne correspond plus à une fiche du guide.</p>
						<Link to="/guide">Parcourir les { articles.length } fiches</Link>
					</div> :
					<Index/> }
				<footer><Link to="/guide">Guide d’utilisation</Link><Link to="/privacy-policy">CGU et confidentialité</Link></footer>
			</div>
		</div>
	);
}

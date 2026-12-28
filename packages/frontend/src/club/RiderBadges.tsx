import {
	ArrowLeftRight, Bike, Cake, CalendarDays, Camera, Check, Compass, Flag, Gauge, Globe2, Handshake, Heart, House, LockKeyhole, Map, Mountain, MountainSnow, Route, Signpost, Sun, Users, Wrench, Calendar, Earth, Award,
} from "lucide-preact";
import {
	useMemo, useState,
} from "preact/hooks";
import {
	Atlas, levels, riderProgress,
} from "./riderProgress";
import { Tabs } from "./shared";

const categories = {
	rides: "Balades",
	atlas: "Exploration",
	crew: "En groupe",
	calendar: "Calendrier",
	garage: "Garage",
};
const icons: Record<string, typeof Flag> = {
	rides: Flag,
	distance: Route,
	privateRides: LockKeyhole,
	modes: ArrowLeftRight,
	passes: Mountain,
	departments: Compass,
	countries: Earth,
	passReturns: Heart,
	rideDepartments: Map,
	ridePasses: MountainSnow,
	rideCountries: Globe2,
	companions: Users,
	clubRides: Handshake,
	trips: Signpost,
	months: CalendarDays,
	weekdays: Calendar,
	years: Cake,
	seasons: Sun,
	bikeRides: Bike,
	bikeDistance: Gauge,
	bikes: House,
	bikePhotos: Camera,
	maintenance: Wrench,
};

type Badge = ReturnType<typeof riderProgress>["badges"][number];
const number = (n: number) => n.toLocaleString("fr-FR");
function Medal({ badge }: { badge: Badge }) {
	const Icon = icons[badge.metric] ?? Award;
	const phone = badge.metric === "privateRides" || badge.metric === "modes";
	return (
		<article className="hb-item h-full !content-between" data-active={badge.earned}>
			<div className="hb-list">
				<div className="hb-between">
					<div className={badge.earned ? "rounded-2xl p-3 bg-teal/15 text-teal" : "rounded-2xl p-3 bg-surface-1/30 text-subtext-0"}>
						<Icon size={22} aria-hidden="true"/>
					</div>
					<span className={badge.earned ? "text-copper font-bold" : "text-subtext-0"}>+{ badge.xp } XP</span>
				</div>
				<strong>{ badge.title }</strong>
				<small>{ badge.goal }</small>
			</div>
			{ badge.earned ?
				<span className="hb-chip mt-1"><Check />Obtenu</span> :
				phone ?
					<small>Sur l’app</small> :
					badge.count == null ?
						<small>{ badge.category === "atlas" ? "Tracé GPS requis" : "Entretien indisponible" }</small> :
						<div className="flex items-center gap-3 tabular-nums">
							<progress aria-label={badge.title} max={badge.target} value={badge.count}/>
							<small className="whitespace-nowrap">{ number(badge.count) } / { number(badge.target) }</small>
						</div> }
		</article>
	);
}

export function RiderBadges({
	book, atlas,
}: {
	book: Parameters<typeof riderProgress>[0];
	atlas?: Atlas;
}) {
	const p = useMemo(() => riderProgress(book, atlas), [book, atlas]);
	const [filter, setFilter] = useState<"all" | "earned" | "locked">("all");
	const visible = p.badges.filter(b => filter === "all" || b.earned === (filter === "earned"));
	return (
		<section className="hb-stack">
			<div className="hb-between">
				<h2>Mes badges · { p.unlocked } sur { p.badges.length } obtenus</h2>
				<Tabs
					current={filter}
					items={{
						all: "Tous",
						earned: "Obtenus",
						locked: "À débloquer",
					}}
					onSelect={setFilter}
				/>
			</div>
			<div className="hb-item">
				<div className="hb-between">
					<div className="hb-row">
						<span className="hb-chip"><Award/>Niveau { p.level }</span>
						<strong className="hb-metric">{ p.current.title }</strong>
					</div>
					<strong className="text-teal tabular-nums">{ number(p.xp) } XP</strong>
				</div>
				<progress aria-label="Progression du niveau" value={p.next ? p.xp - p.current.xp : 1} max={p.next ? p.next.xp - p.current.xp : 1}/>
				<div className="hb-between">
					<small>{ p.next ? `Encore ${number(p.next.xp - p.xp)} XP pour « ${p.next.title} »` : "Niveau maximal atteint" }</small>
					{ p.closest && <small>Prochain badge · { p.closest.title } (+{ p.closest.xp } XP)</small> }
				</div>
				<details>
					<summary>Les { levels.length } niveaux</summary>
					<ol className="hb-grid">
						{ levels.map((level, index) =>
							<li className={index === p.level - 1 ? "text-teal font-bold" : ""} key={level.xp}>
								{ index + 1 }. { level.title } · { number(level.xp) } XP
							</li>) }
					</ol>
				</details>
			</div>
			<small>
				Sur le web, la progression tient compte des trajets du compte et du garage.
				Les balades privées comptent uniquement dans l’app, y compris après synchronisation avec votre compte.
				{ p.missingDistance && " Certaines distances sont inconnues." }
				{ p.unknownService && " Certains entretiens sont indisponibles." }
			</small>
			{ !visible.length && <p>Aucun badge dans cette sélection.</p> }
			{ Object.entries(categories).map(([category, label]) => {
				const group = visible.filter(b => b.category === category);
				if (!group.length) { return null; }
				const all = p.badges.filter(b => b.category === category);
				return (
					<details key={category} open={category === "rides" || filter !== "all"}>
						<summary>{ label } · { all.filter(b => b.earned).length } / { all.length }</summary>
						<div className="hb-grid">
							{ group.map(b => <Medal badge={b} key={b.title} />) }
						</div>
					</details>
				);
			}) }
		</section>
	);
}

import {
	useState, useEffect,
} from "preact/hooks";
import { setGarageName } from "../club/useGarageName";
import {
	Link, useSearchParams,
} from "react-router-dom";
import {
	RefreshCw, CalendarDays, Users, Wrench, LockKeyhole,
} from "lucide-preact";
import { useUser } from "../user/useUser";
import { usePanel } from "../portal/usePanel";
import {
	Feedback, Tabs,
} from "../club/shared";
import { Button } from "../components/Button/Button";
import { Calendar } from "./Calendar";
import { Logbook } from "./Logbook";
import { Ascents } from "./Ascents";
import { Garage } from "./Garage";
import { Group } from "./Group";
import { Challenges } from "./Challenges";
import { Story } from "./Story";
import { seasonView } from "./model";
import type {
	Board, Season,
} from "./model";
import "./sports.css";

const categories: {
	title: string;
	Icon: typeof CalendarDays;
	views: Record<string, string>
}[] = [
	{
		title: "Entraînement",
		Icon: CalendarDays,
		views: {
			calendrier: "Calendrier",
			activites: "Mes activités",
			ascensions: "Mes ascensions",
		},
	},
	{
		title: "Matériel",
		Icon: Wrench,
		views: {
			composants: "Composants",
			consommation: "Consommation",
		},
	},
	{
		title: "Club",
		Icon: Users,
		views: {
			club: "Séances du club",
			defis: "Défis",
			recit: "Récit de saison",
		},
	},
];
export default function SportsSeason() {
	const { user } = useUser();
	const [params, change] = useSearchParams();
	const section = params.get("vue") ?? "";
	const category = categories.find(item => Object.prototype.hasOwnProperty.call(item.views, section)) ?? categories[0];
	const view = Object.prototype.hasOwnProperty.call(category.views, section) ? section : "calendrier";
	function select(next: string) {
		if (next !== view) { change(seasonView(params, next)); }
	}
	return (
		<div className="hb-stack hb-enter season">
			<nav className="hb-between" aria-label="Ma saison">
				<div className="hb-tabs">
					{ categories.map(({
						title, Icon, views,
					}) =>
						<button
							type="button"
							className="inline-flex items-center gap-1"
							key={title}
							aria-pressed={category.views === views}
							onClick={() => { if (category.views !== views) { select(Object.keys(views)[0]); } }}
						>
							<Icon aria-hidden="true" size={16} />
							{ title }
						</button>) }
				</div>
				<Link className="text-teal font-semibold" to="/garage">
					Mon garage →
				</Link>
			</nav>
			<div className="hb-between">
				<Tabs items={category.views} current={view} onSelect={select} />
				{ category === categories[2] ?
					<small className="hb-row">
						<Users size={15} />
						Avec mon club
					</small> :
					<small className="hb-row">
						<LockKeyhole size={15} />
						Visible par moi uniquement
					</small> }
			</div>
			{ category === categories[2] ? <Collective key={user?.id} view={view} /> : <Individual key={user?.id} view={view} /> }
		</div>
	);
}

function Individual({ view }: { view: string }) {
	const { user } = useUser();
	const {
		data, busy, status, send, refresh,
	} = usePanel<Season>("/season");
	const [changed, conflict] = useState(false);
	useEffect(() => {
		if (data && data.owner === user?.id) {
			setGarageName(data.owner, data.bikes.some(b => b.activity !== "moto"), "season");
		}
	}, [data, user?.id]);
	if (!data || data.owner !== user?.id) {
		return <Feedback status={status} retry={refresh} />;
	}
	const props = {
		view: data,
		busy,
		send: async (body: object) => {
			const result = await send(
				{
					...body,
					revision: data.revision,
				},
				(code) => {
					conflict(code === 409);
					return code === 409;
				},
			);
			if (result) {
				conflict(false);
			}
			return result;
		},
	};
	return (
		<>
			{ changed &&
				<p role="alert" className="hb-item text-yellow">
					Votre saison a changé. Vérifiez la nouvelle version avant de valider à nouveau.
				</p> }
			{ view === "activites" ?
				<Logbook {...props} refresh={refresh} /> :
				view === "ascensions" ?
					<Ascents {...props} /> :
					view === "calendrier" ?
						<Calendar {...props} /> :
						<Garage key={view} {...props} energy={view === "consommation"} /> }
			<Button className="justify-self-start" tone="secondary" disabled={busy} onClick={refresh}>
				<RefreshCw size={16} />
				Actualiser ma saison
			</Button>
		</>
	);
}
function Collective({ view }: { view: string }) {
	const {
		data, busy, status, send, refresh,
	} = usePanel<Board>("/season/club");
	if (!data) {
		return <Feedback status={status} retry={refresh} />;
	}
	const props = {
		board: data,
		busy,
		send,
	};
	return (
		<>
			{ view === "club" ?
				<Group {...props} /> :
				view === "defis" ?
					<Challenges {...props} /> :
					<Story {...props} refresh={refresh} /> }
			<Button className="justify-self-start" tone="secondary" disabled={busy} onClick={refresh}>
				<RefreshCw size={16} />
				Actualiser le club
			</Button>
		</>
	);
}

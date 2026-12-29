/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import {
	Link,
	useLocation,
} from "react-router-dom";
import { ComponentChildren } from "preact";
import { clsx } from "clsx";
import {
	Bike, Goal, Bell, MapPin, Fuel, Vote, Map as RoadMap, Building2, CalendarDays, Flag, Mail, Route, Settings, User, Users,
} from "lucide-preact";
import { useUser } from "../user/useUser.tsx";
import { EUserScope } from "../types/EUserScope.ts";
import { useSideBar } from "./useSideBar.tsx";

const icons = new Map([
	["events", CalendarDays],
	["balades", CalendarDays],
	["notifications", Bell],
	["garage", Bike],
	["saison", Goal],
	["places", MapPin],
	["polls", Vote],
	["fuel", Fuel],
	["roadbook", RoadMap],
	["users", Users],
	["invitations", Mail],
	["journeys", Route],
	["reports", Flag],
	["conf", Settings],
	["account", User],
]);

interface SideBarMenuProps {
	to: string,
	children: ComponentChildren,
	indent?: boolean,
	disabled?: boolean
}

export function SideBarMenu(props: SideBarMenuProps) {
	const { setVisible } = useSideBar();
	const location = useLocation();
	const { user } = useUser();
	const section = props.to.split("/").pop() ?? "";
	const Icon = icons.get(section) ?? Building2;
	const path = user?.scope === EUserScope.Root ? props.to : props.to.replace(/^\/associations\/\d+\//, "/");
	const isActive = location.pathname === props.to || location.pathname === path ||
		icons.has(section) && location.pathname.startsWith(`${path}/`);
	const className = clsx(
		"nav-entry flex items-center gap-2 px-2 py-2.5 rounded-xl text-sm transition-all font-medium",
		isActive ?
			"bg-surface-0/50 text-text border border-surface-2/30" :
			"text-subtext-0 hover:bg-surface-0/40 hover:text-text",
		props.indent === true && "ml-3",
		props.disabled && "opacity-40 grayscale cursor-not-allowed hover:bg-transparent hover:text-subtext-0",
	);

	if (props.disabled) {
		return (
			<div
				className={className}
				aria-disabled={"true"}
			>
				<Icon size={17} className={"shrink-0"}/><span>{ props.children }</span>
			</div>
		);
	}

	return (
		<Link
			className={className}
			aria-current={isActive ? "page" : undefined}
			to={props.to}
			onClick={() => setVisible(false)}
		>
			<Icon size={17} className={"shrink-0"}/><span>{ props.children }</span>
		</Link>
	);
}

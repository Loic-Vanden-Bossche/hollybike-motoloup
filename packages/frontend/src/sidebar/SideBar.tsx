/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import { useGarageName } from "../club/useGarageName";
import { ClubLogo } from "../associations/ClubIdentity";
import { Brand } from "../theme/Brand.tsx";
import { SideBarMenu } from "./SideBarMenu.tsx";
import { useUser } from "../user/useUser.tsx";
import {
	useMemo, useEffect, useRef,
} from "preact/hooks";
import { useSideBar } from "./useSideBar.tsx";
import { TAssociation } from "../types/TAssociation.ts";
import { useConfMode } from "../utils/useConfMode.tsx";
import { clsx } from "clsx";
import {
	BookOpen, X,
} from "lucide-preact";
import { Link } from "react-router-dom";
import { useOnboardingMode } from "../home/OnboardingModeContext.tsx";
import { EUserScope } from "../types/EUserScope.ts";

export function SideBar() {
	const { user } = useUser();
	const garageName = useGarageName(user?.id);
	const { onboardingMode } = useOnboardingMode();
	const {
		association, visible, setVisible,
	} = useSideBar();
	const { onPremise } = useConfMode();

	const close = useRef<HTMLButtonElement>(null);
	useEffect(() => {
		if (!visible) { return; }
		const trigger = document.activeElement;
		const background = document.getElementById("workspace");
		const large = window.matchMedia("(min-width: 48rem)");
		const onResize = () => { if (large.matches) { setVisible(false); } };
		large.addEventListener("change", onResize);
		const frame = requestAnimationFrame(() => {
			if (background) { background.inert = true; }
			close.current?.focus({ preventScroll: true });
		});
		const onKey = (event: KeyboardEvent) => {
			if (event.key === "Escape") { setVisible(false); }
		};
		document.addEventListener("keydown", onKey);
		return () => {
			cancelAnimationFrame(frame);
			large.removeEventListener("change", onResize);
			if (background) { background.inert = false; }
			document.removeEventListener("keydown", onKey);
			if (trigger instanceof HTMLElement && trigger.isConnected) { trigger.focus({ preventScroll: true }); }
		};
	}, [visible, setVisible]);

	const content = useMemo(() => {
		if (user?.scope === EUserScope.Root && onPremise === false) {
			return rootMenu(association, onboardingMode);
		} else if (user?.scope === EUserScope.Admin || user?.scope === EUserScope.Root) {
			return adminMenu(user.association, false, onboardingMode);
		} else {
			return userMenu(onboardingMode, garageName);
		}
	}, [
		user,
		garageName,
		onPremise,
		association,
		onboardingMode,
	]);

	return (
		<div
			className={"fixed inset-0 p-3 sm:p-4 md:p-6 pointer-events-none"}
			style={{ zIndex: 8_000 }}
		>
			<div
				className={clsx(
					"absolute inset-0 md:hidden transition-all duration-200 cursor-pointer",
					visible ?
						"bg-crust/40 backdrop-blur-sm pointer-events-auto" :
						"bg-transparent backdrop-blur-0 pointer-events-none",
				)}
				onClick={() => setVisible(false)}
			/>
			<aside
				id={"navigation"} aria-label={"Navigation principale"}
				className={clsx(
					"relative w-[min(84vw,17rem)] md:w-52 md:min-w-52 h-full pointer-events-auto cursor-auto",
					"ui-glass-panel",
					"flex-col flex md:translate-x-0 gap-1 p-3",
					"transition-transform duration-200",
					visible ? "translate-x-0" : "invisible md:visible -translate-x-[calc(100%+4rem)]",
				)}
				onClick={e => e.stopPropagation()}
			>
				{ /* Logo */ }
				<Link className={"self-stretch py-3 text-center mr-9 md:mr-0"} onClick={() => setVisible(false)} to={"/"}>
					{ user?.association ? <ClubLogo compact club={user.association} fallback={<Brand/>}/> : <Brand/> }
				</Link>

				{ /* Close button (mobile) */ }
				<button
					ref={close} aria-label={"Fermer le menu"}
					className={clsx(
						"absolute top-4 right-3 md:hidden min-h-11 min-w-11",
						"p-2 rounded-xl",
						"ui-trigger",
						"text-subtext-1 hover:text-text hover:bg-surface-0/60",
						"transition-colors",
					)}
					onClick={() => setVisible(false)}
				>
					<X size={16} />
				</button>

				{ /* Navigation */ }
				<div className={clsx("flex-1 min-h-0 flex flex-col overflow-y-auto gap-1 mt-2 pr-1")}>
					{ onboardingMode &&
						<div className={"mx-2 mb-2 px-3 py-2 rounded-xl border border-blue/30 bg-blue/10"}>
							<p className={"text-[11px] uppercase tracking-[0.12em] text-blue font-bold"}>
								Premiers pas
							</p>
							<p className={"text-xs text-subtext-1 mt-1"}>
								Terminez la configuration pour accéder à toutes les rubriques.
							</p>
						</div> }
					{ content }
					{ (user?.scope === EUserScope.Root || user?.scope === EUserScope.Admin) &&
						<>
							{ onPremise && <SideBarMenu disabled={onboardingMode} to="/conf">Configuration</SideBarMenu> }
							<p className="text-[10px] uppercase tracking-widest font-bold text-subtext-1 px-2 mt-4">Mon club · { user.association?.name }</p>
							<SideBarMenu disabled={onboardingMode} to="/balades">Mes balades</SideBarMenu>
							<SideBarMenu disabled={onboardingMode} to="/reports">Signalements</SideBarMenu>
							<SideBarMenu disabled={onboardingMode} to="/polls">Sondages</SideBarMenu>
							<SideBarMenu disabled={onboardingMode} to="/places">Lieux du club</SideBarMenu>
							<SideBarMenu disabled={onboardingMode} to="/roadbook">Roadbook</SideBarMenu>
							<SideBarMenu disabled={onboardingMode} to="/fuel">Carburant</SideBarMenu>
							<SideBarMenu disabled={onboardingMode} to="/saison">Ma saison</SideBarMenu>
							<SideBarMenu disabled={onboardingMode} to="/garage">{ garageName }</SideBarMenu>
						</> }
				</div>
				<div className={"pt-1 border-t border-surface-2/30 px-2"}>
					<Link className="flex items-center gap-2 min-h-11 text-[13px] text-teal font-bold hover:underline" to="/guide" onClick={() => setVisible(false)}>
						<BookOpen size={17} aria-hidden="true"/> Guide d’utilisation
					</Link>
					<Link
						className={"block text-[11px] text-subtext-1 hover:text-subtext-0 transition-colors truncate"}
						to={"/privacy-policy"}
						onClick={() => setVisible(false)}
					>
						CGU et confidentialité
					</Link>
				</div>
			</aside>
		</div>
	);
}

function adminMenu(
	association: TAssociation | undefined,
	root: boolean,
	onboardingMode: boolean,
) {
	let menus = [
		<SideBarMenu disabled={onboardingMode} to={`/associations/${association?.id}`}>
			{ root ? association?.name : "Mon association" }
		</SideBarMenu>,
		<SideBarMenu disabled={onboardingMode} to={`/associations/${association?.id}/invitations`} indent={root}>
			{ root ? "Invitations" : "Mes invitations" }
		</SideBarMenu>,
		<SideBarMenu disabled={onboardingMode} to={`/associations/${association?.id}/users`} indent={root}>
			{ root ? "Utilisateurs" : "Mes utilisateurs" }
		</SideBarMenu>,
		<SideBarMenu disabled={onboardingMode} to={`/associations/${association?.id}/events`} indent={root}>
			{ root ? "Événements" : "Mes événements" }
		</SideBarMenu>,
		<SideBarMenu disabled={onboardingMode} to={`/associations/${association?.id}/journeys`} indent={root}>
			{ root ? "Bibliothèque de trajets" : "Mes trajets" }
		</SideBarMenu>,
	];
	if (root) {
		menus = [
			<div className={"mx-4 my-2"}>
				<div className={"h-px bg-surface-2/30"} />
			</div>,
			...menus,
		];
	}
	return menus;
}

function rootMenu(association: TAssociation | undefined, onboardingMode: boolean) {
	const menu = [
		<p className={"text-[10px] font-bold uppercase tracking-[0.2em] text-subtext-1 px-4 mb-1 mt-3"}>
			Navigation
		</p>,
		<SideBarMenu disabled={onboardingMode} to={"/associations"}>
			Associations
		</SideBarMenu>,
		<SideBarMenu disabled={onboardingMode} to={"/invitations"}>
			Invitations
		</SideBarMenu>,
		<SideBarMenu disabled={onboardingMode} to={"/users"}>
			Utilisateurs
		</SideBarMenu>,
		<SideBarMenu disabled={onboardingMode} to={"/events"}>
			Événements
		</SideBarMenu>,
		<SideBarMenu disabled={onboardingMode} to={"/journeys"}>
			Bibliothèque de trajets
		</SideBarMenu>,
	];

	if (association !== undefined) {
		menu.push(<p className={"text-[10px] font-bold uppercase tracking-[0.2em] text-subtext-1 px-4 mb-1 mt-3"}>{ association.name }</p>);
		menu.push(...adminMenu(association, true, onboardingMode));
	}
	return menu;
}

function userMenu(onboardingMode: boolean, garageName:string) {
	return [
		<SideBarMenu disabled={onboardingMode} to="/balades">Mes balades</SideBarMenu>,
		<SideBarMenu disabled={onboardingMode} to="/polls">Sondages</SideBarMenu>,
		<SideBarMenu disabled={onboardingMode} to="/notifications">Notifications</SideBarMenu>,
		<SideBarMenu disabled={onboardingMode} to="/saison">Ma saison</SideBarMenu>,
		<SideBarMenu disabled={onboardingMode} to="/garage">{ garageName }</SideBarMenu>,
		<SideBarMenu disabled={onboardingMode} to={"/account"}>
			Mon compte
		</SideBarMenu>,
	];
}

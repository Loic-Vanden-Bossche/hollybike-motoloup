/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import { useGarageName } from "../club/useGarageName";
import { ThemePicker } from "../theme/ThemePicker.tsx";
import {
	DropDown,
	DropDownElement,
} from "../components/DropDown/DropDown.tsx";
import { useUser } from "../user/useUser.tsx";
import { useAuth } from "../auth/context.tsx";
import { useMemo } from "preact/hooks";
import { InboxLink } from "../club/Inbox";
import {
	Menu, UserRound,
} from "lucide-preact";

import { useSideBar } from "../sidebar/useSideBar.tsx";
import { clsx } from "clsx";
import {
	matchPath, useLocation, useNavigate,
} from "react-router-dom";
import { useOnboardingMode } from "../home/OnboardingModeContext.tsx";

export function Header() {
	const { user } = useUser();
	const garageName = useGarageName(user?.id);
	const { disconnect } = useAuth();
	const {
		visible, setVisible,
	} = useSideBar();
	const { onboardingMode } = useOnboardingMode();
	const location = useLocation();
	const navigate = useNavigate();

	const pageMeta = useMemo(() => {
		const { pathname } = location;

		const rules: {
			pattern: string,
			title: string,
			subtitle: string
		}[] = [
			{
				pattern: "/balades/:id?",
				title: "Mes balades",
				subtitle: "Sorties du club et inscriptions",
			},
			{
				pattern: "/season",
				title: "Membres",
				subtitle: "Saison, sections et renouvellements",
			},
			{
				pattern: "/polls/:id?",
				title: "Sondages du club",
				subtitle: "Disponibilités, choix du parcours et résultats",
			},
			{
				pattern: "/notifications",
				title: "Notifications",
				subtitle: "Activité de votre compte et rappels de sortie",
			},
			{
				pattern: "/places",
				title: "Lieux du club",
				subtitle: "Les lieux partagés dans votre club",
			},
			{
				pattern: "/saison",
				title: "Ma saison",
				subtitle: "Entraînement, matériel et défis du club",
			},
			{
				pattern: "/garage",
				title: garageName,
				subtitle: "Garage, carnet de route et entretien personnels",
			},
			{
				pattern: "/collections",
				title: "Collections",
				subtitle: "Vos lieux favoris et vos liens de partage",
			},
			{
				pattern: "/voyage/:id",
				title: "Voyage",
				subtitle: "Journées, réservations et comptes du séjour",
			},
			{
				pattern: "/atelier/:id",
				title: "Atelier de parcours",
				subtitle: "Propositions, observations et horaires de la sortie",
			},
			{
				pattern: "/roadbook",
				title: "Roadbook",
				subtitle: "Tracer une étape ou générer une boucle",
			},
			{
				pattern: "/weather",
				title: "Météo du parcours",
				subtitle: "Prévisions et comparaison des heures de départ",
			},
			{
				pattern: "/replay",
				title: "Relecture 3D",
				subtitle: "Revivez l’étape en immersion",
			},
			{
				pattern: "/conditions",
				title: "Conditions de route",
				subtitle: "Avis à proximité de l’étape",
			},
			{
				pattern: "/supplies",
				title: "Ravitaillement",
				subtitle: "Eau, pompes, ateliers et pauses à proximité du parcours",
			},
			{
				pattern: "/fuel",
				title: "Carburant",
				subtitle: "Prix, autonomie et détours sur le parcours",
			},
			{
				pattern: "/",
				title: "Tableau de bord",
				subtitle: "Vue d'ensemble de votre espace",
			},
			{
				pattern: "/associations",
				title: "Associations",
				subtitle: "Gérez les organisations et leurs paramètres",
			},
			{
				pattern: "/associations/new",
				title: "Nouvelle association",
				subtitle: "Créez une nouvelle structure",
			},
			{
				pattern: "/associations/:id/invitations",
				title: "Invitations",
				subtitle: "Suivez et gérez les invitations",
			},
			{
				pattern: "/associations/:id/users",
				title: "Utilisateurs",
				subtitle: "Administrez les comptes membres",
			},
			{
				pattern: "/associations/:id/events",
				title: "Événements",
				subtitle: "Planifiez et suivez les événements",
			},
			{
				pattern: "/associations/:id/journeys",
				title: "Bibliothèque de trajets",
				subtitle: "Organisez les itinéraires de l'association",
			},
			{
				pattern: "/associations/:id",
				title: "Association",
				subtitle: "Détails et configuration de l'association",
			},
			{
				pattern: "/reports",
				title: "Signalements",
				subtitle: "Modération de l’association",
			},
			{
				pattern: "/users",
				title: "Utilisateurs",
				subtitle: "Administrez les comptes et accès",
			},
			{
				pattern: "/users/:id",
				title: "Profil utilisateur",
				subtitle: "Consultez et modifiez les informations du compte",
			},
			{
				pattern: "/invitations",
				title: "Invitations",
				subtitle: "Gérez les invitations en cours",
			},
			{
				pattern: "/invitations/new",
				title: "Nouvelle invitation",
				subtitle: "Créez une invitation membre",
			},
			{
				pattern: "/events",
				title: "Événements",
				subtitle: "Liste et statut des événements",
			},
			{
				pattern: "/events/new",
				title: "Créer un événement",
				subtitle: "Préparez un nouvel événement",
			},
			{
				pattern: "/events/:id",
				title: "Détail de l'événement",
				subtitle: "Informations, participants et suivi",
			},
			{
				pattern: "/user-journey/:id",
				title: "Parcours utilisateur",
				subtitle: "Visualisez les données de trajet",
			},
			{
				pattern: "/journeys",
				title: "Bibliothèque de trajets",
				subtitle: "Gérez vos fichiers GPX et GeoJSON",
			},
			{
				pattern: "/journeys/new",
				title: "Nouveau trajet",
				subtitle: "Importez un nouvel itinéraire",
			},
			{
				pattern: "/journeys/view/:id",
				title: "Détail du trajet",
				subtitle: "Consultez les informations du parcours",
			},
			{
				pattern: "/conf",
				title: "Configuration",
				subtitle: "Paramètres techniques de l'application",
			},

			{
				pattern: "/account",
				title: "Mon compte",
				subtitle: "Consultez et gérez votre compte",
			},
			{
				pattern: "/account/delete",
				title: "Suppression du compte",
				subtitle: "Supprimez votre compte de manière définitive",
			},
		];

		const match = rules.find(rule => matchPath({
			path: rule.pattern,
			end: true,
		}, pathname));
		if (match) {
			return {
				title: match.title,
				subtitle: match.subtitle,
			};
		}

		return {
			title: "Administration",
			subtitle: "Gestion de votre plateforme",
		};
	}, [location.pathname, garageName]);

	return (
		<header className={"flex flex-col sm:flex-row sm:items-center justify-between gap-3 sm:gap-4 relative z-10"}>
			<div className={"flex items-center gap-3 min-w-0 w-full sm:w-auto"}>
				<button
					className={clsx(
						"md:!hidden",
						"flex min-h-11 items-center gap-2 px-3 py-2 rounded-xl",
						"ui-trigger",
						"text-text hover:bg-surface-0/60 transition-all",
					)}
					aria-expanded={visible} aria-controls={"navigation"} onClick={() => setVisible(true)}
				>
					<Menu size={18} />
					<span className={"text-sm"}>Menu</span>
				</button>
				<div className={"min-w-0"}>
					<h1 className={"text-lg md:text-2xl font-bold tracking-tight leading-tight break-words sm:truncate"}>
						{ pageMeta.title }
					</h1>
					<p className={"hidden sm:block text-sm text-subtext-1 truncate"}>
						{ pageMeta.subtitle }
					</p>
				</div>
			</div>
			<div className={"flex items-center gap-2 sm:gap-3 w-full sm:w-auto justify-end flex-wrap sm:flex-nowrap"}>
				{ onboardingMode &&
					<span className={"inline-flex text-xs px-2.5 sm:px-3 py-2 rounded-xl border border-blue/30 bg-blue/10 text-blue font-semibold whitespace-nowrap"}>
						Premiers pas
					</span> }
				{ !onboardingMode && user && <InboxLink/> }
				<ThemePicker/>
				<DropDown text={<><UserRound className="hidden max-[365px]:block" size={17} aria-hidden="true"/><span className="max-[365px]:sr-only">{ user?.username }</span></>}>
					<DropDownElement onClick={() => navigate("/account")}>Mon compte</DropDownElement>
					<DropDownElement onClick={disconnect}>Se déconnecter</DropDownElement>
				</DropDown>
			</div>
		</header>
	);
}

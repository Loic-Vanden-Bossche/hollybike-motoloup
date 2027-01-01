import {
	lazy, Suspense,
} from "preact/compat";
import { Polls } from "./club/Polls";
import { Inbox } from "./club/Inbox";
import { Feedback } from "./club/shared";
import "@fontsource-variable/inter";
/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import {
	matchPath, useLocation,
	Navigate,
	RouterProvider, createBrowserRouter,
} from "react-router-dom";
import Login from "./auth/Login.tsx";
import {
	useEffect, useMemo,
} from "preact/hooks";
import { useAuth } from "./auth/context.tsx";
import { useTheme } from "./theme/context.tsx";
import { Root } from "./Root.tsx";
import { Home } from "./home/Home.tsx";
import { clsx } from "clsx";

import { ListAssociations } from "./associations/listAssociations/ListAssociations.tsx";
import { Association } from "./associations/Association.tsx";
import { ListUser } from "./user/listUser/ListUser.tsx";
import { Conf } from "./conf/Conf.tsx";
import { UserDetail } from "./user/userDetail/UserDetail.tsx";
import { ListInvitations } from "./invitations/ListInvitations.tsx";
import { CreateInvitation } from "./invitations/CreateInvitation.tsx";
import { CreateAssociation } from "./associations/CreateAssociation.tsx";
import { ToastContainer } from "react-toastify";
import "react-toastify/dist/ReactToastify.css";
import { ListEvent } from "./events/ListEvent.tsx";
import { PublicDifficulty } from "./events/Difficulty";
import { CreateEvent } from "./events/CreateEvent.tsx";
import { EventDetail } from "./events/EventDetail.tsx";
import { ListJourneys } from "./journey/ListJourneys.tsx";
import { JourneyView } from "./journey/JourneyView.tsx";
import { NewJourney } from "./journey/NewJourney.tsx";
import { useConfMode } from "./utils/useConfMode.tsx";
import { CGU } from "./page/CGU.tsx";
import { Invite } from "./page/Invite.tsx";
import { UserJourney } from "./events/UserJourney.tsx";
import { ChangePassword } from "./changePassword/ChangePassword.tsx";
import { NotFound } from "./page/NotFound.tsx";
import { DeleteAccount } from "./account/DeleteAccount.tsx";
import { Reports } from "./reports/Reports.tsx";
import { Account } from "./account/Account.tsx";
import { useUser } from "./user/useUser.tsx";
import { EUserScope } from "./types/EUserScope.ts";

import { Season } from "./portal/Season";

const Guide = lazy(() => import("./guide/Guide"));
const RideTools = lazy(() => import("./club/RideTools"));
const Agenda = lazy(() => import("./portal/Agenda"));
const MemberRide = lazy(() => import("./portal/MemberRide"));
const Voyage = lazy(() => import("./voyage/Voyage"));
const Friend = lazy(() => import("./voyage/Friend"));
const SportsSeason = lazy(() => import("./season/SportsSeason"));
const Workshop = lazy(() => import("./workshop/Workshop"));
const Collections = lazy(() => import("./workshop/Collections"));
const SharedPlaces = lazy(async() => ({ default: (await import("./workshop/Collections")).SharedPlaces }));
const Garage = lazy(() => import("./club/Garage"));
function InitialSetup() {
	const {
		confMode, configurationStatus, reloadConfMode,
	} = useConfMode();
	if (confMode === undefined) { return <Feedback status={configurationStatus} retry={reloadConfMode}/>; }
	return confMode ? <Navigate to="/conf" replace/> : <Conf/>;
}

function WorkspaceGate() {
	const auth = useAuth();
	const { user } = useUser();
	const {
		onPremise, installationStatus, reloadConfMode,
	} = useConfMode();
	const {
		pathname, search, hash,
	} = useLocation();
	if (auth.loading) {
		return <div role={"status"} className={"grid place-items-center h-full"}>Ouverture de votre espace…</div>;
	}
	if (!auth.isLoggedIn) {
		return <Navigate to={`/login?redirect=${ encodeURIComponent(pathname + search + hash)}`} replace/>;
	}
	if (!user) {
		return (
			<div className={"flex flex-col items-center justify-center h-full gap-4 p-5 text-center"}>
				<p role={"alert"}>Impossible de charger votre profil.</p>
				<button className={"ui-button ride-primary px-4 py-3"} onClick={() => location.reload()}>Réessayer</button>
				<button className={"ui-trigger px-4 py-3"} onClick={auth.disconnect}>Se déconnecter</button>
			</div>
		);
	}
	if (user.scope !== EUserScope.Admin && user.scope !== EUserScope.Root) {
		const ride = matchPath("/events/:id", pathname);
		if (ride && /^\d+$/.test(ride.params.id ?? "")) {
			return <Navigate to={`/balades/${ride.params.id}${search}${hash}`} replace/>;
		}
		if (![
			"/balades/:id?",
			"/polls/:id?",
			"/notifications",
			"/garage",
			"/saison",
			"/collections",
			"/atelier/:id",
			"/voyage/:id",
			"/user-journey/:id",
			"/account",
			"/account/delete",
		].some(route => matchPath(route, pathname))) {
			return <Navigate to="/balades" replace/>;
		}
	}
	if (matchPath("/associations", pathname) || matchPath("/associations/new", pathname)) {
		if (user.scope !== EUserScope.Root || onPremise) {
			return <Navigate to={`/associations/${user.association.id}`} replace/>;
		}
		if (onPremise === undefined) {
			return <Feedback status={installationStatus} retry={reloadConfMode}/>;
		}
	}
	return <Root/>;
}

export function App() {
	const theme = useTheme();
	const protectedRoute = useMemo(() => [
		{
			path: "balades",
			element: <Suspense fallback={<p>Ouverture de l’agenda…</p>}><Agenda/></Suspense>,
		},
		{
			path: "balades/:id",
			element: <Suspense fallback={<p>Ouverture de la sortie…</p>}><MemberRide/></Suspense>,
		},
		{
			path: "season",
			element: <Season office/>,
		},
		{
			path: "polls/:id?",
			element: <Polls/>,
		},
		{
			path: "notifications",
			element: <Inbox/>,
		},
		{
			path: "voyage/:id",
			element: <Suspense fallback={<p>Ouverture du voyage…</p>}><Voyage/></Suspense>,
		},
		{
			path: "atelier/:id",
			element: <Suspense fallback={<p>Ouverture de l’atelier…</p>}><Workshop/></Suspense>,
		},
		{
			path: "collections",
			element: <Suspense fallback={<p>Ouverture des collections…</p>}><Collections/></Suspense>,
		},
		{
			path: "saison",
			element: <Suspense fallback={<p>Ouverture de la saison…</p>}><SportsSeason/></Suspense>,
		},
		{
			path: "garage",
			element: <Suspense fallback={<p>Ouverture du garage…</p>}><Garage/></Suspense>,
		},
		...[
			"places",
			"supplies",
			"roadbook",
			"fuel",
			"weather",
			"conditions",
			"replay",
		].map(path => ({
			path,
			element: <Suspense fallback={<p>Ouverture de la carte…</p>}><RideTools key={path}/></Suspense>,
		})),
		{
			path: "/",
			element: <Home/>,
		},
		{
			path: "associations",
			element: <ListAssociations/>,
		},
		{
			path: "associations/new",
			element: <CreateAssociation/>,
		},
		{
			path: "associations/:id",
			element: <Association/>,
		},
		{
			path: "users",
			element: <ListUser/>,
		},
		{
			path: "reports",
			element: <Reports/>,
		},
		{
			path: "users/:id",
			element: <UserDetail/>,
		},
		{
			path: "associations/:id/invitations",
			element: <ListInvitations/>,
		},
		{
			path: "associations/:id/users",
			element: <ListUser/>,
		},
		{
			path: "associations/:id/events",
			element: <ListEvent/>,
		},
		{
			path: "associations/:id/journeys",
			element: <ListJourneys/>,
		},
		{
			path: "invitations",
			element: <ListInvitations/>,
		},
		{
			path: "invitations/new",
			element: <CreateInvitation/>,
		},
		{
			path: "events",
			element: <ListEvent/>,
		},
		{
			path: "events/new",
			element: <CreateEvent/>,
		},
		{
			path: "events/:id",
			element: <EventDetail/>,
		},
		{
			path: "user-journey/:id",
			element: <UserJourney/>,
		},
		{
			path: "journeys",
			element: <ListJourneys/>,
		},
		{
			path: "journeys/view/:id",
			element: <JourneyView/>,
		},
		{
			path: "journeys/new",
			element: <NewJourney/>,
		},
		{
			path: "conf",
			element: <Conf/>,
		},
		{
			path: "account",
			element: <Account/>,
		},
		{
			path: "account/delete",
			element: <DeleteAccount/>,
		},
		{
			path: "not-found",
			element: <NotFound/>,
		},
		{
			path: "*",
			element: <NotFound/>,
		},
	], []);
	const router = useMemo(() => createBrowserRouter([
		{
			path: "/",
			element: <WorkspaceGate/>,
			children: protectedRoute,
		},
		{
			path: "/guide/:articleId?",
			element: <Suspense fallback={<p role="status">Ouverture du guide…</p>}><Guide/></Suspense>,
		},
		{
			path: "/login",
			element: <Login/>,
		},
		{
			path: "/forbidden",
			element: <Invite forbidden/>,
		},
		{
			path: "/conf-mode",
			element: <InitialSetup/>,
		},
		{
			path: "/privacy-policy",
			element: <CGU/>,
		},
		{
			path: "/difficulty/:token",
			element: <PublicDifficulty/>,
		},
		{
			path: "/proche",
			element: <Suspense fallback={<p>Vérification du lien…</p>}><Friend/></Suspense>,
		},
		{
			path: "/collection",
			element: <Suspense fallback={<p>Ouverture des lieux…</p>}><SharedPlaces/></Suspense>,
		},
		{
			path: "/discovery",
			element: <Invite/>,
		},
		{
			path: "/invite",
			element: <Invite/>,
		},
		{
			path: "/change-password",
			element: <ChangePassword/>,
		},
	]), [protectedRoute]);

	const { confMode } = useConfMode();
	useEffect(() => () => router.dispose(), [router]);
	useEffect(() => {
		if (confMode === false && router.state.location.pathname !== "/conf-mode" &&
			!matchPath("/guide/*", router.state.location.pathname)) {
			router.navigate("/conf-mode", { replace: true });
		}
	}, [confMode, router]);

	const themeDark = theme.dark;

	return (
		<main
			style={theme.palette.variables}
			className={clsx(themeDark && "dark", theme.palette.maps && "club-theme", "fixed inset-0 w-full min-h-dvh overflow-x-hidden text-text")}
		>
			<RouterProvider router={ router } />
			<ToastContainer
				style={{ zIndex: 100000 }}
				pauseOnHover={false}
				pauseOnFocusLoss={false}
				position={"bottom-right"}
				autoClose={3500}
				theme={themeDark ? "dark" : "light"}
			/>
		</main>
	);
}

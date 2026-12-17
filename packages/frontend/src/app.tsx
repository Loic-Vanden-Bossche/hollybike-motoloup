import "@fontsource-variable/inter";
/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import {
	matchPath,
	Navigate,
	RouterProvider, createBrowserRouter,
} from "react-router-dom";
import Login from "./auth/Login.tsx";
import {
	useEffect, useMemo, useState,
} from "preact/hooks";
import { useAuth } from "./auth/context.tsx";
import { useTheme } from "./theme/context.tsx";
import { Root } from "./Root.tsx";
import { Home } from "./home/Home.tsx";
import { clsx } from "clsx";
import { useSystemDarkMode } from "./utils/systemDarkMode.ts";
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

export function App() {
	const [loaded, setLoaded] = useState(false);
	const auth = useAuth();
	const { user } = useUser();
	const theme = useTheme();
	const systemDark = useSystemDarkMode();
	const isRegularUser = user?.scope === EUserScope.User;
	const publicRoute = useMemo(() => [
		"/login",
		"/conf-mode",
		"/privacy-policy",
		"/invite",
		"/change-password",
		"/forbidden",
	], []);
	const protectedRoute = useMemo(() => {
		if (isRegularUser) {
			return [
				{
					path: "/",
					element: <Navigate to={"/account"} replace={true}/>,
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
					path: "*",
					element: <Navigate to={"/account"} replace={true}/>,
				},
			];
		}

		return [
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
		];
	}, [isRegularUser]);
	const router = createBrowserRouter([
		{
			path: "/",
			element: <Root/>,
			children: protectedRoute,
		},
		{
			path: "/login",
			element: <Login/>,
		},
		{
			path: "/forbidden",
			element: <p>"Interdit d'être ici"</p>,
		},
		{
			path: "/conf-mode",
			element: <Conf/>,
		},
		{
			path: "/privacy-policy",
			element: <CGU/>,
		},
		{
			path: "/invite",
			element: <Invite/>,
		},
		{
			path: "/change-password",
			element: <ChangePassword/>,
		},
	]);

	const { confMode } = useConfMode();

	useEffect(() => {
		if (!auth.loading) {
			setLoaded(true);
		}
	}, [auth.loading]);

	useEffect(() => {
		if (loaded) {
			if (confMode === false) {
				router.navigate("/conf-mode");
			} else if (!auth.isLoggedIn) {
				const {
					pathname,
					search,
					hash,
				} = router.state.location;
				const isPublicRoute = publicRoute.some(path => matchPath({
					path,
					end: true,
				}, pathname) !== null);

				if (!isPublicRoute) {
					const redirect = `${pathname}${search}${hash}`;
					router.navigate(`/login?redirect=${encodeURIComponent(redirect)}`);
				}
			}
		}
	}, [
		confMode,
		auth.isLoggedIn,
		loaded,
		publicRoute,
	]);

	const themeDark = useMemo(() => theme.theme === "dark" || theme.theme === "os" && systemDark, [theme.theme]);

	return (
		<main
			className={clsx(themeDark && "dark", "fixed inset-0 w-full min-h-dvh overflow-x-hidden text-text")}
		>
			<RouterProvider router={ router } />
			<ToastContainer
				style={{ zIndex: 100000 }}
				pauseOnHover={false}
				pauseOnFocusLoss={false}
				position={"top-right"}
				theme={themeDark ? "dark" : "light"}
			/>
		</main>
	);
}

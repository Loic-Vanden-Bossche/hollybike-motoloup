/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import { WorkspaceScroll } from "./WorkspaceScroll.tsx";
import { Header } from "./header/Header.tsx";
import {
	Contours, useClubFavicon,
} from "./theme/Brand.tsx";
import {
	matchPath, Outlet, useLocation, useNavigate,
} from "react-router-dom";
import { SideBar } from "./sidebar/SideBar.tsx";
import { clsx } from "clsx";
import {
	useCallback, useEffect, useMemo, useState,
} from "preact/hooks";
import { useUser } from "./user/useUser.tsx";
import { EUserScope } from "./types/EUserScope.ts";
import { TOnboarding } from "./types/TOnboarding.ts";
import { api } from "./utils/useApi.ts";
import {
	getNextOnboardingStep,
	getOnboardingSteps,
	isOnboardingComplete,
} from "./home/onboardingFlow.ts";
import { OnboardingModeContext } from "./home/OnboardingModeContext.tsx";
import {
	completeOnboardingStep,
	ONBOARDING_REFRESH_EVENT,
} from "./home/onboardingActions.ts";

export function Root() {
	useClubFavicon();
	const { user } = useUser();
	const location = useLocation();
	const navigate = useNavigate();
	const accountPage = !!matchPath("/account", location.pathname) || !!matchPath("/account/delete", location.pathname);
	const [onboarding, setOnboarding] = useState<TOnboarding | undefined>(undefined);
	const [onboardingLoading, setOnboardingLoading] = useState(false);
	const [advancing, setAdvancing] = useState(false);

	const onboardingSteps = useMemo(
		() => getOnboardingSteps({
			userId: user?.id,
			associationId: user?.association?.id,
		}),
		[user?.id, user?.association?.id],
	);

	const refreshOnboarding = useCallback(async () => {
		if (user?.id === undefined || user?.association?.id === undefined || user.scope === EUserScope.User) {
			setOnboarding(undefined);
			return;
		}

		setOnboardingLoading(true);
		const res = await api<TOnboarding>("/associations/me/onboarding");
		if (res.status === 200 && res.data !== undefined) {
			setOnboarding(res.data);
		}
		setOnboardingLoading(false);
	}, [
		user?.id,
		user?.association?.id,
		user?.scope,
	]);

	useEffect(() => {
		refreshOnboarding();
	}, [refreshOnboarding]);

	useEffect(() => {
		const onRefresh = () => {
			refreshOnboarding();
		};

		window.addEventListener(ONBOARDING_REFRESH_EVENT, onRefresh);
		return () => {
			window.removeEventListener(ONBOARDING_REFRESH_EVENT, onRefresh);
		};
	}, [refreshOnboarding]);

	useEffect(() => {
		if (onboardingLoading || accountPage) {
			return;
		}

		const nextStep = getNextOnboardingStep(onboarding, onboardingSteps);
		if (nextStep === undefined) {
			return;
		}

		const isAllowed = onboardingSteps.some(step =>
			step.allowedPathPatterns.some(pattern => matchPath({
				path: pattern,
				end: true,
			}, location.pathname) !== null));
		if (!isAllowed && nextStep.entryPath !== undefined && location.pathname !== nextStep.entryPath) {
			navigate(nextStep.entryPath, { replace: true });
		}
	}, [
		location.pathname,
		accountPage,
		navigate,
		onboarding,
		onboardingLoading,
		onboardingSteps,
	]);

	const nextStep = useMemo(() => getNextOnboardingStep(onboarding, onboardingSteps), [onboarding, onboardingSteps]);
	const activeStepIndex = useMemo(() => {
		const byPath = onboardingSteps.findIndex(step =>
			step.allowedPathPatterns.some(pattern => matchPath({
				path: pattern,
				end: true,
			}, location.pathname) !== null));
		if (byPath !== -1) {
			return byPath;
		}
		if (nextStep === undefined) {
			return -1;
		}
		return onboardingSteps.findIndex(step => step.key === nextStep.key);
	}, [
		location.pathname,
		nextStep,
		onboardingSteps,
	]);
	const activeStep = useMemo(() => {
		if (activeStepIndex < 0 || activeStepIndex >= onboardingSteps.length) {
			return undefined;
		}
		return onboardingSteps[activeStepIndex];
	}, [activeStepIndex, onboardingSteps]);
	const previousStep = useMemo(() => {
		if (activeStepIndex <= 0) {
			return undefined;
		}
		return onboardingSteps[activeStepIndex - 1];
	}, [activeStepIndex, onboardingSteps]);
	const followingStep = useMemo(() => {
		if (activeStepIndex < 0 || activeStepIndex + 1 >= onboardingSteps.length) {
			return undefined;
		}
		return onboardingSteps[activeStepIndex + 1];
	}, [activeStepIndex, onboardingSteps]);
	const onboardingMode = useMemo(
		() => !isOnboardingComplete(onboarding) && nextStep !== undefined,
		[onboarding, nextStep],
	);

	return (
		<OnboardingModeContext.Provider
			value={{
				loading: onboardingLoading,
				onboardingMode,
				onboarding,
				nextStep,
			}}
		>
			<div
				id={"workspace"}
				className={clsx(
					"ride-canvas box-border h-dvh overflow-hidden p-3 sm:p-4 md:p-6",
					"flex flex-col gap-4 sm:gap-6 md:pl-64",
					"transition-all duration-200 relative",
				)}
			>
				<Contours/>
				<Header/>
				<WorkspaceScroll>
					{ onboardingMode && !accountPage &&
							<div className={"ui-glass-panel border-blue/30 bg-blue/10 px-4 sm:px-5 py-4 flex flex-col lg:flex-row lg:items-center lg:justify-between gap-3"}>
								<div className={"min-w-0"}>
									<h2 className={"text-base md:text-lg font-bold tracking-tight text-blue"}>
										Premiers pas · { activeStepIndex + 1 } sur { onboardingSteps.length }
									</h2>
									<p className={"text-sm text-subtext-1"}>
										{ activeStep?.title !== undefined && activeStep?.description !== undefined ?
											`${activeStep.title}. ${activeStep.description}` :
											"Suivez les étapes pour terminer la configuration." }
									</p>
								</div>
								{ activeStep &&
									<div className={"flex flex-col sm:flex-row sm:items-center gap-2 sm:justify-end"}>
										<button
											className={"ui-trigger px-4 py-2 font-semibold text-subtext-1 border-surface-2/40 hover:border-surface-2/60 whitespace-nowrap disabled:opacity-40 disabled:cursor-default w-full sm:w-auto"}
											disabled={advancing || previousStep?.entryPath === undefined}
											onClick={() => {
												if (previousStep?.entryPath !== undefined) {
													navigate(previousStep.entryPath);
												}
											}}
										>
											Précédent
										</button>
										<button
											className={"ui-button ride-primary px-4 py-3 font-semibold whitespace-nowrap disabled:opacity-60 disabled:cursor-default w-full sm:w-auto"}
											aria-label={followingStep && `Continuer vers l’étape ${followingStep.title}`}
											disabled={advancing}
											onClick={async () => {
												if (onboarding === undefined || activeStep === undefined || advancing) {
													return;
												}
												setAdvancing(true);
												if (onboarding[activeStep.key] === false) {
													if (!await completeOnboardingStep(activeStep.key)) { setAdvancing(false); return; }
												}

												if (followingStep?.entryPath !== undefined) {
													navigate(followingStep.entryPath);
												} else {
													sessionStorage.setItem("show_onboarding_summary", "1");
													navigate("/");
												}
												setAdvancing(false);
											}}
										>
											{ followingStep === undefined ? "Terminer" : "Continuer" }
										</button>
									</div> }
							</div> }
					<Outlet/>
				</WorkspaceScroll>
			</div>
			<SideBar/>
		</OnboardingModeContext.Provider>
	);
}

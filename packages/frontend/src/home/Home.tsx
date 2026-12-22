import { ClubAgenda } from "../club/ClubAgenda";
/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import {
	CalendarDays, Mail, Route, Users,
} from "lucide-preact";
import { Link } from "react-router-dom";
import { Card } from "../components/Card/Card.tsx";
import { useApi } from "../utils/useApi.ts";
import { useOnboardingMode } from "./OnboardingModeContext.tsx";
import { TAssociationInsights } from "../types/TAssociationInsights.ts";
import {
	matchPath,
	useLocation,
	useNavigate,
} from "react-router-dom";
import { useUser } from "../user/useUser.tsx";
import {
	useEffect,
	useMemo, useState,
} from "preact/hooks";
import {
	lazy, Suspense,
} from "preact/compat";
import { EChartsCoreOption } from "echarts/core";
import {
	getNextOnboardingStep,
	getOnboardingSteps,
	isOnboardingComplete,
} from "./onboardingFlow.ts";
import {
	CheckCircle2,
	CircleDashed,
} from "lucide-preact";
import { Button } from "../components/Button/Button.tsx";
import { Plus } from "lucide-preact";
import { completeOnboardingStep } from "./onboardingActions.ts";
import { ClubBanner } from "../associations/ClubIdentity";
import { useTheme } from "../theme/context.tsx";


const Chart = lazy(() => import("../components/Chart/EChart.tsx")
	.then(module => ({ default: module.EChart }))
	.catch(() => ({ default: () => <p role={"status"}>Graphique indisponible. Rechargez la page pour réessayer.</p> })));

function EChart(props: {
	option: EChartsCoreOption,
	height: number
}) {
	return (
		<Suspense fallback={<div role={"status"} className={"grid place-items-center text-sm text-subtext-1"} style={{ height: props.height }}>Chargement du graphique…</div>}>
			<Chart {...props}/>
		</Suspense>
	);
}

export function Home() {
	const { onboarding: onboardingData } = useOnboardingMode();
	const insights = useApi<TAssociationInsights>("/associations/me/insights", []);
	const insightsData = insights.data;
	const location = useLocation();
	const navigate = useNavigate();
	const [advancing, setAdvancing] = useState(false);
	const [showOnboardingSummary, setShowOnboardingSummary] = useState(false);
	const user = useUser();
	const chartColors = useTheme().palette.charts;

	const steps = useMemo(() => getOnboardingSteps({
		userId: user.user?.id,
		associationId: user.user?.association?.id,
	}), [user.user?.id, user.user?.association?.id]);

	const nextStep = useMemo(() => getNextOnboardingStep(onboardingData, steps), [onboardingData, steps]);
	const activeStepIndex = useMemo(() => {
		const byPath = steps.findIndex(step =>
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
		return steps.findIndex(step => step.key === nextStep.key);
	}, [
		location.pathname,
		nextStep,
		steps,
	]);
	const activeStep = useMemo(() => {
		if (activeStepIndex < 0 || activeStepIndex >= steps.length) {
			return undefined;
		}
		return steps[activeStepIndex];
	}, [activeStepIndex, steps]);
	const previousStep = useMemo(() => {
		if (activeStepIndex <= 0) {
			return undefined;
		}
		return steps[activeStepIndex - 1];
	}, [activeStepIndex, steps]);
	const followingStep = useMemo(() => {
		if (activeStepIndex < 0 || activeStepIndex + 1 >= steps.length) {
			return undefined;
		}
		return steps[activeStepIndex + 1];
	}, [activeStepIndex, steps]);
	const completedSteps = useMemo(() => {
		if (onboardingData === undefined) {
			return 0;
		}
		return steps.filter(step => onboardingData[step.key]).length;
	}, [onboardingData, steps]);
	const complete = !!onboardingData && isOnboardingComplete(onboardingData);

	useEffect(() => {
		if (!complete) {
			setShowOnboardingSummary(false);
			return;
		}

		const shouldShow = sessionStorage.getItem("show_onboarding_summary") === "1";
		if (shouldShow) {
			setShowOnboardingSummary(true);
			sessionStorage.removeItem("show_onboarding_summary");
		} else {
			setShowOnboardingSummary(false);
		}
	}, [complete]);

	const eventsByMonthOption = useMemo<EChartsCoreOption | undefined>(() => {
		if (insightsData === undefined) {
			return undefined;
		}

		const months = Array.from(new Set(insightsData.events_by_month.map(item => `${item.year}-${item.month.toString().padStart(2, "0")}`)))
			.sort();
		const countByMonthAndStatus = new Map<string, number>();
		insightsData.events_by_month.forEach((item) => {
			const monthKey = `${item.year}-${item.month.toString().padStart(2, "0")}`;
			countByMonthAndStatus.set(`${monthKey}-${item.status}`, item.count);
		});
		const statuses = [
			{
				key: "scheduled",
				label: "Prévus",
				color: chartColors.sapphire,
			},
			{
				key: "pending",
				label: "Brouillons",
				color: chartColors.yellow,
			},
			{
				key: "now",
				label: "En cours",
				color: chartColors.teal,
			},
			{
				key: "finished",
				label: "Terminés",
				color: chartColors.text,
			},
			{
				key: "cancelled",
				label: "Annulés",
				color: chartColors.red,
			},
		];

		return {
			tooltip: {
				trigger: "axis",
				confine: true,
				backgroundColor: chartColors.tooltipBg,
				borderColor: chartColors.tooltipBorder,
				textStyle: { color: chartColors.tooltipText },
			},
			grid: {
				left: 8,
				right: 8,
				bottom: 12,
				top: 76,
				containLabel: true,
			},
			legend: {
				top: 0,
				itemWidth: 10,
				itemHeight: 10,
				itemGap: 8,
				textStyle: { color: chartColors.text },
			},
			xAxis: {
				type: "category",
				data: months.map(month => new Date(`${month }-01T00:00:00Z`).toLocaleDateString("fr-FR", {
					month: "short",
					year: "2-digit",
					timeZone: "UTC",
				})),
				axisLabel: { color: chartColors.text },
				axisLine: { lineStyle: { color: chartColors.axisLine }},
			},
			yAxis: {
				type: "value",
				minInterval: 1,
				axisLabel: { color: chartColors.text },
				axisLine: { lineStyle: { color: chartColors.axisLine }},
				splitLine: { lineStyle: { color: chartColors.splitLine }},
			},
			series: statuses.map(status => ({
				name: status.label,
				type: "bar",
				stack: "events",
				barMaxWidth: 30,
				itemStyle: {
					color: status.color,
					borderRadius: [
						4,
						4,
						0,
						0,
					],
				},
				data: months.map(month => countByMonthAndStatus.get(`${month}-${status.key}`) ?? 0),
			})),
		};
	}, [insightsData, chartColors]);

	const invitationFunnelOption = useMemo<EChartsCoreOption | undefined>(() => {
		if (insightsData === undefined) {
			return undefined;
		}

		const labels = [
			"Créés",
			"Actifs",
			"Utilisés",
			"Expirés",
			"Désactivés",
			"Saturés",
		];
		const values = [
			insightsData.invitation_funnel.total_created,
			insightsData.invitation_funnel.active_links,
			insightsData.invitation_funnel.used_links,
			insightsData.invitation_funnel.expired_links,
			insightsData.invitation_funnel.disabled_links,
			insightsData.invitation_funnel.saturated_links,
		];

		return {
			tooltip: {
				trigger: "axis",
				confine: true,
				axisPointer: { type: "shadow" },
				backgroundColor: chartColors.tooltipBg,
				borderColor: chartColors.tooltipBorder,
				textStyle: { color: chartColors.tooltipText },
			},
			grid: {
				left: 8,
				right: 20,
				bottom: 0,
				top: 12,
				containLabel: true,
			},
			xAxis: {
				type: "value",
				minInterval: 1,
				axisLabel: { color: chartColors.text },
				axisLine: { lineStyle: { color: chartColors.axisLine }},
				splitLine: { lineStyle: { color: chartColors.splitLine }},
			},
			yAxis: {
				type: "category",
				data: labels,
				axisLabel: { color: chartColors.text },
				axisLine: { lineStyle: { color: chartColors.axisLine }},
			},
			series: [
				{
					type: "bar",
					data: values,
					itemStyle: {
						color: chartColors.lavender,
						borderRadius: 8,
					},
					barWidth: "55%",
				},
			],
		};
	}, [insightsData, chartColors]);

	const journeyAdoptionOption = useMemo<EChartsCoreOption | undefined>(() => {
		if (insightsData === undefined) {
			return undefined;
		}

		const withJourney = insightsData.journey_adoption.total_events_with_journey;
		const withoutJourney = Math.max(0, insightsData.journey_adoption.total_events - withJourney);

		return {
			tooltip: {
				trigger: "item",
				confine: true,
				backgroundColor: chartColors.tooltipBg,
				borderColor: chartColors.tooltipBorder,
				textStyle: { color: chartColors.tooltipText },
			},
			title: {
				text: `${insightsData.journey_adoption.adoption_rate_percent.toLocaleString("fr-FR", { maximumFractionDigits: 1 })} %`,
				subtext: "Adoption",
				left: "center",
				top: "38%",
				textStyle: {
					fontSize: 26,
					fontWeight: 800,
					color: chartColors.textStrong,
				},
				subtextStyle: {
					color: chartColors.text,
					fontSize: 12,
				},
			},
			legend: {
				bottom: 0,
				textStyle: { color: chartColors.text },
			},
			series: [
				{
					type: "pie",
					radius: ["52%", "72%"],
					avoidLabelOverlap: true,
					label: { show: false },
					data: [
						{
							value: withJourney,
							name: "Avec trajet",
							itemStyle: { color: chartColors.green },
						},
						{
							value: withoutJourney,
							name: "Sans trajet",
							itemStyle: { color: chartColors.surface },
						},
					],
				},
			],
		};
	}, [insightsData, chartColors]);

	const userStatusOption = useMemo<EChartsCoreOption | undefined>(() => {
		if (insightsData === undefined) {
			return undefined;
		}

		const labelByKey: Record<string, string> = {
			enabled: "Actifs",
			disabled: "Désactivés",
		};

		return {
			tooltip: {
				trigger: "item",
				confine: true,
				backgroundColor: chartColors.tooltipBg,
				borderColor: chartColors.tooltipBorder,
				textStyle: { color: chartColors.tooltipText },
			},
			legend: {
				bottom: 0,
				textStyle: { color: chartColors.text },
			},
			series: [
				{
					type: "pie",
					radius: "68%",
					center: ["50%", "45%"],
					data: insightsData.users_by_status.map(bucket => ({
						value: bucket.count,
						name: labelByKey[bucket.key] ?? bucket.key,
						itemStyle: { color: bucket.key === "enabled" ? chartColors.blue : chartColors.red },
					})),
					label: {
						color: chartColors.textStrong,
						formatter: "{d}%",
					},
				},
			],
		};
	}, [insightsData, chartColors]);

	const lastLoginOption = useMemo<EChartsCoreOption | undefined>(() => {
		if (insightsData === undefined) {
			return undefined;
		}

		const labelByKey: Record<string, string> = {
			"0_7_days": "0-7j",
			"8_30_days": "8-30j",
			"31_90_days": "31-90j",
			"91_plus_days": "91j+",
		};

		return {
			tooltip: {
				trigger: "axis",
				confine: true,
				axisPointer: { type: "shadow" },
				backgroundColor: chartColors.tooltipBg,
				borderColor: chartColors.tooltipBorder,
				textStyle: { color: chartColors.tooltipText },
			},
			grid: {
				left: 8,
				right: 8,
				bottom: 0,
				top: 12,
				containLabel: true,
			},
			xAxis: {
				type: "category",
				data: insightsData.user_last_login_buckets.map(bucket => labelByKey[bucket.key] ?? bucket.key),
				axisLabel: { color: chartColors.text },
				axisLine: { lineStyle: { color: chartColors.axisLine }},
			},
			yAxis: {
				type: "value",
				minInterval: 1,
				axisLabel: { color: chartColors.text },
				axisLine: { lineStyle: { color: chartColors.axisLine }},
				splitLine: { lineStyle: { color: chartColors.splitLine }},
			},
			series: [
				{
					type: "bar",
					data: insightsData.user_last_login_buckets.map(bucket => bucket.count),
					barMaxWidth: 40,
					itemStyle: {
						color: chartColors.mauve,
						borderRadius: [
							8,
							8,
							0,
							0,
						],
					},
				},
			],
		};
	}, [insightsData, chartColors]);

	return (
		<div className={"flex flex-col gap-6"}>
			{ complete && user.user?.association &&
				<section className={"ride-hero"}>
					{ user.user.association.brand?.images?.cover ? <ClubBanner club={user.user.association}/> :
						<svg viewBox={"0 0 540 190"} fill={"none"} aria-hidden={"true"}>
							<path fill={"currentColor"} opacity=".09" d="M0 190 130 82 176 115 320 12 432 90 540 35V190Z"/>
							<path fill={"currentColor"} opacity=".14" d="M0 190 207 117 277 151 413 61 540 129V190Z"/>
							<path className={"ride-line"} pathLength="1" stroke={"currentColor"} strokeWidth="5" strokeLinecap="round" d="M70 168C110 119 236 165 234 125S144 111 167 84S319 135 360 99S314 68 342 46S420 53 460 33"/>
							<circle cx="70" cy="168" r="8" fill={"currentColor"}/>
							<circle cx="460" cy="33" r="19" fill="rgb(var(--color-copper))" opacity=".22"/>
							<circle cx="460" cy="33" r="10" fill="rgb(var(--color-copper))"/>
						</svg> }
					<span className={"ride-kicker"}>{ user.user.association.brand?.tagline || "Association" }</span>
					<h2>{ user.user.association.name }</h2>
					<Button onClick={() => navigate("/events/new")}><Plus size={18}/>Créer un événement</Button>
				</section> }
			{ complete && <ClubAgenda/> }
			{ onboardingData && showOnboardingSummary &&
				<Card>
					<h2 className={"text-xl font-bold tracking-tight mb-2"}>Premiers pas</h2>
					<p className={"text-sm text-subtext-1 mb-6"}>
						{ complete ? "Configuration terminée." : `${completedSteps}/${steps.length} étapes terminées` }
					</p>

					<div className={"flex flex-col gap-4"}>
						{ steps.map((step, index) =>
							<div key={step.key} className={"flex items-start gap-3 p-3 rounded-xl border border-surface-2/20 bg-surface-0/20"}>
								{ onboardingData[step.key] ?
									<CheckCircle2 className={"text-green mt-0.5"} size={18} /> :
									<CircleDashed className={"text-blue mt-0.5"} size={18} /> }
								<div className={"flex flex-col gap-0.5 min-w-0"}>
									<p className={"text-sm font-semibold text-text"}>{ index + 1 }. { step.title }</p>
									<p className={"text-sm text-subtext-1"}>{ step.description }</p>
								</div>
							</div>) }
					</div>

					{ !complete && activeStep?.entryPath &&
						<div className={"mt-6 pt-4 border-t border-surface-2/20"}>
							<div className={"flex items-center gap-3"}>
								<button
									className={"text-sm font-semibold text-subtext-1 hover:text-text transition-all disabled:opacity-40 disabled:cursor-default"}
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
									className={"ui-button ride-primary px-4 py-3 text-sm font-semibold transition-all disabled:opacity-60 disabled:cursor-default"}
									aria-label={followingStep && `Continuer vers l’étape ${followingStep.title}`}
									disabled={advancing}
									onClick={async () => {
										if (onboardingData === undefined || activeStep === undefined || advancing) {
											return;
										}
										setAdvancing(true);
										if (onboardingData[activeStep.key] === false) {
											if (!await completeOnboardingStep(activeStep.key)) { setAdvancing(false); return; }
										}
										if (followingStep?.entryPath !== undefined) {
											navigate(followingStep.entryPath);
										} else {
											navigate("/");
										}
										setAdvancing(false);
									}}
								>
									{ followingStep === undefined ? "Terminer" : "Continuer" }
								</button>
							</div>
						</div> }
				</Card> }

			<Card>
				<div className={"flex flex-col gap-1 mb-4"}>
					<h2 className={"text-xl font-bold tracking-tight"}>Activité de l’association</h2>
					<p className={"text-sm text-subtext-1"}>
						Retrouvez les chiffres clés et accédez aux listes de votre association.
					</p>
				</div>

				{ insightsData && user.user?.association &&
					<div className={"ride-stats dashboard-links mb-6"}>
						{ ([
							[
								"events",
								CalendarDays,
								"Événements",
								insightsData.journey_adoption.total_events,
							],
							[
								"journeys",
								Route,
								"Trajets",
								insightsData.journey_adoption.total_journeys,
							],
							[
								"invitations",
								Mail,
								"Invitations actives",
								insightsData.invitation_funnel.active_links,
							],
							[
								"users",
								Users,
								"Utilisateurs",
								insightsData.users_by_status.reduce((sum, item) => sum + item.count, 0),
							],
						] as const).map(([
							path,
							Icon,
							label,
							count,
						]) =>
							<Link key={path} to={`/associations/${user.user?.association?.id}/${path}`}>
								<Icon/><strong>{ count }</strong><span>{ label }</span>
							</Link>) }
					</div> }
				{ insights.status === 0 &&
					<p className={"text-sm text-subtext-1"}>Chargement des statistiques…</p> }

				{ insights.status !== 0 && insights.status !== 200 &&
					<p className={"text-sm text-red"}>
						Impossible de charger les statistiques ({ insights.message ?? `code ${insights.status}` }).
					</p> }

				{ insights.status === 200 && insightsData && eventsByMonthOption && invitationFunnelOption && journeyAdoptionOption && userStatusOption && lastLoginOption &&
					<div className={"grid grid-cols-1 xl:grid-cols-2 gap-4 sm:gap-6"}>
						<Card className={"bg-surface-0/15"}>
							<h3 className={"text-base font-semibold text-text mb-1"}>Événements par mois</h3>
							<p className={"text-xs text-subtext-1 mb-3"}>Volume mensuel par statut</p>
							<EChart option={eventsByMonthOption} height={320} />
						</Card>

						<Card className={"bg-surface-0/15"}>
							<h3 className={"text-base font-semibold text-text mb-1"}>Liens d’invitation</h3>
							<p className={"text-xs text-subtext-1 mb-3"}>Création, utilisation et validité des liens</p>
							{ insightsData.invitation_funnel.total_created > 0 ?
								<EChart option={invitationFunnelOption} height={320} /> :
								<div className={"min-h-48 flex flex-col gap-4 items-center justify-center text-center"}>
									<Mail size={36} className={"text-blue"}/>
									<p>Aucun lien d’invitation créé.</p>
									<Link className={"ui-trigger px-4 py-3"} to={"/invitations/new"}>Créer une invitation</Link>
								</div> }
						</Card>

						<Card className={"bg-surface-0/15"}>
							<h3 className={"text-base font-semibold text-text mb-1"}>Itinéraires associés</h3>
							<p className={"text-xs text-subtext-1 mb-3"}>Part des événements avec un trajet</p>
							<EChart option={journeyAdoptionOption} height={320} />
						</Card>

						<Card className={"bg-surface-0/15"}>
							<h3 className={"text-base font-semibold text-text mb-1"}>Utilisateurs</h3>
							<p className={"text-xs text-subtext-1 mb-3"}>État des comptes et dernière connexion</p>
							<div className={"grid grid-cols-1 gap-4"}>
								<EChart option={userStatusOption} height={250} />
								<EChart option={lastLoginOption} height={230} />
							</div>
						</Card>
					</div> }
			</Card>
		</div>
	);
}

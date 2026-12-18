/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import { toast } from "react-toastify";
import { api } from "../utils/useApi.ts";
import { TOnboarding } from "../types/TOnboarding.ts";

export const ONBOARDING_REFRESH_EVENT = "hollybike:onboarding-refresh";

export function notifyOnboardingRefresh() {
	window.dispatchEvent(new CustomEvent(ONBOARDING_REFRESH_EVENT));
}

export async function completeOnboardingStep(step: keyof TOnboarding) {
	const current = await api<TOnboarding>("/associations/me/onboarding");

	if (current.status === 200 && current.data?.[step] === true) {
		notifyOnboardingRefresh();
		return true;
	}
	if (current.status === 200 && current.data?.[step] === false) {
		const result = await api<TOnboarding>("/associations/me/onboarding", {
			method: "PATCH",
			body: {
				...current.data,
				[step]: true,
			},
		});
		if (result.status >= 200 && result.status < 300) {
			notifyOnboardingRefresh();
			return true;
		}
	}
	toast.error("Impossible de valider cette étape. Réessayez dans un instant.");
	return false;
}

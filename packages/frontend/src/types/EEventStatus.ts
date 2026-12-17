/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import { Option } from "../components/Select/Select.tsx";

export enum EEventStatus {
	Pending= "Pending",
	Scheduled = "Scheduled",
	Cancelled = "Cancelled",
	Finished = "Finished",
	Now = "Now",
}

export const eventStatus = [
	EEventStatus.Pending,
	EEventStatus.Scheduled,
	EEventStatus.Cancelled,
	EEventStatus.Finished,
	EEventStatus.Now,
];

export const eventStatusOptions: Option[] = [
	{
		name: "Brouillon",
		value: EEventStatus.Pending,
	},
	{
		name: "Prévu",
		value: EEventStatus.Scheduled,
	},
	{
		name: "Annulé",
		value: EEventStatus.Cancelled,
	},
	{
		name: "Terminé",
		value: EEventStatus.Finished,
	},
	{
		name: "En cours",
		value: EEventStatus.Now,
	},
];

export function EEventStatusToString(v: EEventStatus) {
	switch (v) {
		case EEventStatus.Pending: return "Brouillon";
		case EEventStatus.Scheduled: return "Prévu";
		case EEventStatus.Cancelled: return "Annulé";
		case EEventStatus.Finished: return "Terminé";
		case EEventStatus.Now: return "En cours";
	}
}

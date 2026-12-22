import type { TEventParticipation } from "./TEventParticipation";
/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import { EEventRole } from "./EEventRole.ts";

export interface TEventCallerParticipation extends Pick<TEventParticipation, "journey"|"stepJourneys"> {
	hasRecordedPositions?: boolean,
	role: EEventRole,
	userId: number,
	isImagesPublic: boolean,
	joinedDateTime: Date
}

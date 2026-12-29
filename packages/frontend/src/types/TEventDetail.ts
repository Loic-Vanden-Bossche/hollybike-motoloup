import type {
	Activity, Difficulty,
} from "../club/activities";
import { TEvent } from "./TEvent.ts";
import { TEventCallerParticipation } from "./TEventCallerParticipation.ts";
import { TJourneyPartial } from "./TJourneyPartial.ts";
import { TEventParticipation } from "./TEventParticipation.ts";
import { TExpense } from "./TExpense.ts";

export interface TEventDetail {
	event: TEvent,
	callerParticipation?: TEventCallerParticipation | null,
	journey_steps: {
		id: number,
		journey_id: number,
		name?: string,
		position: number,
		is_current: boolean,
		activity?: Activity,
		difficulty?: Difficulty,
		pauses?: number[],
		journey: TJourneyPartial
	}[],
	current_step_id?: number,
	current_journey?: TJourneyPartial,
	previewParticipants: TEventParticipation[],
	previewParticipantsCount: number,
	expenses?: TExpense[] | null
}

export interface TEventSummary {
	participants: number,
	completedRiders: number,
	openRecordings: number,
	steps: number,
	plannedMeters?: number | null,
	elevationGainMeters?: number | null,
	recordedMeters?: number | null,
	recordedSeconds?: number | null,
	photos: number,
	finances?: {
		budget?: number | null,
		spent: number
	} | null
}

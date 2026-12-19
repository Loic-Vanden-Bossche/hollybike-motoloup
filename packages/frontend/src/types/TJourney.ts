/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import { TJourneyPartial } from "./TJourneyPartial.ts";
import { TUserPartial } from "./TUserPartial.ts";
import { TPartialAssociation } from "./TPartialAssociation.ts";

export interface TJourney extends TJourneyPartial {
	created_at: Date,
	creator: TUserPartial,
	association: TPartialAssociation
}

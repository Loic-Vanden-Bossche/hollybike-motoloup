/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import { EAssociationStatus } from "./EAssociationStatus.ts";

export interface ClubPalette {
	accent?: string,
	action?: string
}

export interface ClubBrand {
	revision?: number,
	style?: string | null,
	effect?: "none" | "chrome" | "virage" | "grenat" | "glacier" | "dune" | "lilas" | "foret" | "rallye" | null,
	effectIntensity?: number | null,
	membersLabel?: string | null,
	clubLabel?: string | null,
	meetup?: string | null,
	accent?: string,
	action?: string,
	tagline?: string,
	about?: string,
	website?: string,
	email?: string,
	images?: {
		darkLogo?: string,
		compactLogo?: string,
		cover?: string,
		eventCover?: string,
		logo?: string
	},
	day?: ClubPalette,
	night?: ClubPalette
}

export interface TAssociation {
	id: number,
	name: string,
	status: EAssociationStatus,
	picture?: string,
	brand?: ClubBrand
}

export const dummyAssociation: TAssociation = {
	id: -1,
	name: "dummyAssociation",
	status: EAssociationStatus.Enabled,
};

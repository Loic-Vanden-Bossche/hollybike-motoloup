/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import { EAssociationStatus } from "./EAssociationStatus.ts";

export interface ClubBrand {
	revision?: number,
	tagline?: string,
	about?: string,
	website?: string,
	email?: string,
	images?: {
		darkLogo?: string,
		cover?: string,
		eventCover?: string,
		logo?: string
	},
	day?: {
		accent?: string,
		action?: string
	},
	night?: {
		accent?: string,
		action?: string
	}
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

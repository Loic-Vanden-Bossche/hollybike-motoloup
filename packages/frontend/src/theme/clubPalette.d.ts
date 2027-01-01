declare module "*assets/ride_map/club_palette.js" {
	export function blend(a: string, b: string, weight: number): string;
	export function tint(seed: string | undefined, day: boolean): string | undefined;
	export function clubPalette(colors: {
		accent?: string,
		action?: string
	} | undefined, day: boolean): Record<"base" | "panel" | "deep" | "ink" | "muted" | "accent" | "action" | "on", string> | undefined;
}

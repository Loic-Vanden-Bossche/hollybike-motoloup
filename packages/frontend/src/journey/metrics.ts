const number = new Intl.NumberFormat("fr-FR", { maximumFractionDigits: 1 });
export const meters = (value?: number) => value == null ? "—" : `${number.format(value)} m`;
export const speed = (value?: number) => value == null ? "—" : `${number.format(value * 3.6)} km/h`;

export function distance(value?: number) {
	return value == null || value < 1000 ? meters(value) : `${number.format(value / 1000)} km`;
}

export function elapsed(seconds?: number) {
	return seconds == null ? "—" : `${Math.floor(seconds / 3600)} h ${Math.floor(seconds / 60) % 60} min ${seconds % 60} s`;
}

import type { TEvent } from "../types/TEvent";
function escape(value: string) {
	return value
		.replace(/\\/g, "\\\\")
		.replace(/\r\n|\r|\n/g, "\\n")
		.replace(/[,;]/g, m => `\\${ m}`);
}
function fold(line: string) {
	const encoder = new TextEncoder();
	let result = "",
		bytes = 0;
	for (const char of line) {
		const size = encoder.encode(char).length;
		if (bytes + size > 75) {
			result += "\r\n ";
			bytes = 1;
		}
		result += char;
		bytes += size;
	}
	return result;
}
const utc = (d: Date) => `${d.toISOString().replace(/[-:]/g, "").split(".")[0] }Z`;
export function calendar(
	event: Pick<TEvent, "id" | "start_date_time" | "end_date_time" | "name" | "description">,
	origin: string,
) {
	return [
		"BEGIN:VCALENDAR",
		"VERSION:2.0",
		"PRODID:-//HollyBike//Club//FR",
		"BEGIN:VEVENT",
		`UID:sortie-${ event.id }@${ new URL(origin).hostname}`,
		`DTSTAMP:${ utc(new Date())}`,
		`DTSTART:${ utc(event.start_date_time)}`,
		...event.end_date_time ? [`DTEND:${ utc(event.end_date_time)}`] : [],
		`SUMMARY:${ escape(event.name)}`,
		`DESCRIPTION:${ escape(event.description ?? "")}`,
		`URL:${ origin }/events/${ event.id}`,
		"END:VEVENT",
		"END:VCALENDAR",
		"",
	]
		.map(fold)
		.join("\r\n");
}

import {
	useEffect, useState,
} from "preact/hooks";

const sources = new Map<number, {
	rides?: boolean;
	season?: boolean
}>();
const changed = "hollybike:garage-name";
export function setGarageName(owner: number, cycling: boolean, source: "rides" | "season" = "rides") {
	const previous = sources.get(owner);
	if (previous?.[source] === cycling) { return; }
	sources.set(owner, {
		...previous,
		[source]: cycling,
	});
	window.dispatchEvent(new Event(changed));
}

export function useGarageName(owner?: number) {
	const [, refresh] = useState(0);
	useEffect(() => {
		const update = () => refresh(n => n + 1);
		window.addEventListener(changed, update);
		return () => window.removeEventListener(changed, update);
	}, []);
	const known = owner ? sources.get(owner) : undefined;
	return known?.rides || known?.season ? "Mes deux-roues" : "Mon espace moto";
}

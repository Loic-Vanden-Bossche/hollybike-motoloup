import {
	useEffect, useState,
} from "preact/hooks";

const names = new Map<number, string>();
const changed = "hollybike:garage-name";
export function setGarageName(owner: number, cycling: boolean) {
	const label = cycling ? "Mes deux-roues" : "Mon espace moto";
	if (names.get(owner) === label) { return; }
	names.set(owner, label);
	window.dispatchEvent(new Event(changed));
}

export function useGarageName(owner?: number) {
	const [, refresh] = useState(0);
	useEffect(() => {
		const update = () => refresh(n => n + 1);
		window.addEventListener(changed, update);
		return () => window.removeEventListener(changed, update);
	}, []);
	return owner && names.get(owner) || "Mon espace moto";
}

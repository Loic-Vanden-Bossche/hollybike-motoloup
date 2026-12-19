import {
	useEffect, useRef,
} from "preact/hooks";
import { useEventDecision } from "./EventDecision.tsx";
import { useBlocker } from "react-router-dom";

export function useUnsavedEvent(dirty: boolean) {
	const leaving = useRef(false);
	const {
		ask, dialog,
	} = useEventDecision();
	const blocker = useBlocker(() => dirty && !leaving.current);
	useEffect(() => {
		if (blocker.state !== "blocked") { return; }
		let current = true;
		void ask({
			title: "Quitter la sortie ?",
			action: "Quitter sans enregistrer",
			danger: true,
			description: "Les modifications en cours seront perdues.",
		}).then((ok) => {
			if (!current) { return; }
			if (ok) { blocker.proceed(); } else { blocker.reset(); }
		});
		return () => { current = false; };
	}, [blocker]);
	useEffect(() => {
		const warn = (event: BeforeUnloadEvent) => {
			if (dirty && !leaving.current) {
				event.preventDefault();
				event.returnValue = true;
			}
		};
		window.addEventListener("beforeunload", warn);
		return () => window.removeEventListener("beforeunload", warn);
	}, [dirty]);
	return {
		allowLeave: () => { leaving.current = true; },
		leaveDialog: dialog,
	};
}

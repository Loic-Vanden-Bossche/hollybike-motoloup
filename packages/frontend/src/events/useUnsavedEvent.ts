import {
	useEffect, useRef,
} from "preact/hooks";
import { useBlocker } from "react-router-dom";

export function useUnsavedEvent(dirty: boolean) {
	const leaving = useRef(false);
	useBlocker(() => dirty && !leaving.current && !window.confirm("Quitter sans enregistrer vos modifications ?"));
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
	return () => { leaving.current = true; };
}

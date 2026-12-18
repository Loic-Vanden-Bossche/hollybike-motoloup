import {
	ComponentChildren, createContext,
} from "preact";
import {
	useContext, useLayoutEffect, useMemo, useRef,
} from "preact/hooks";
import { useLocation } from "react-router-dom";

type Visit = {
	top: number,
	lists: Map<string, unknown>
};
const VisitContext = createContext<Visit | null>(null);

// Search terms stay in memory, scoped to this history entry and list.
export function useListMemory<T>(key: string) {
	const visit = useContext(VisitContext);
	return useMemo(() => ({
		initial: visit?.lists.get(key) as T | undefined,
		save: (value: T) => visit?.lists.set(key, value),
	}), [visit, key]);
}

export function WorkspaceScroll({ children }: { children: ComponentChildren }) {
	const { key } = useLocation();
	const history = useRef(new Map<string, Visit>());
	const viewport = useRef<HTMLDivElement>(null);
	const content = useRef<HTMLDivElement>(null);
	const visit = useMemo(() => {
		const entries = history.current;
		const entry = entries.get(key) ?? {
			top: 0,
			lists: new Map(),
		};
		entries.set(key, entry);
		if (entries.size > 24) { entries.delete(entries.keys().next().value!); }
		return entry;
	}, [key]);

	useLayoutEffect(() => {
		const region = viewport.current!;
		const target = visit.top;
		let restoring = target > 0;
		const observer = new ResizeObserver(restore);
		function finish() {
			observer.disconnect();
			restoring = false;
		}
		function restore() {
			region.scrollTo({
				top: target,
				behavior: "instant",
			});
			if (region.scrollTop >= target - 1) { finish(); }
		}
		function record() {
			if (!restoring) { visit.top = region.scrollTop; }
		}
		// Rows arrive asynchronously. Yield as soon as the user interacts.
		if (restoring) { observer.observe(content.current!); }
		restore();
		const timeout = window.setTimeout(finish, 4000);
		const gestures = [
			"wheel",
			"pointerdown",
			"keydown",
			"touchstart",
		];
		gestures.forEach(event => region.addEventListener(event, finish));
		region.addEventListener("scroll", record);
		if (key !== "default") { region.focus({ preventScroll: true }); }
		return () => {
			finish();
			clearTimeout(timeout);
			gestures.forEach(event => region.removeEventListener(event, finish));
			region.removeEventListener("scroll", record);
		};
	}, [visit, key]);

	return (
		<VisitContext.Provider value={visit}>
			<div
				ref={viewport} role={"region"} aria-label={"Contenu principal"} tabIndex={-1}
				className={"flex-1 min-h-0 overflow-y-auto overflow-x-hidden pr-1 outline-none"}
			>
				<div ref={content} className={"workspace-content flex flex-col gap-4 sm:gap-6"}>
					{ children }
				</div>
			</div>
		</VisitContext.Provider>
	);
}

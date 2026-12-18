/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import {
	Head, Sort,
} from "./Head.tsx";
import { useListMemory } from "../../WorkspaceScroll.tsx";
import { useApi } from "../../utils/useApi.ts";
import {
	useCallback,
	useEffect, useMemo, useRef, useState,
} from "preact/hooks";
import { ColumnLabel } from "./Cell.tsx";
import {
	Search as SearchIcon, SearchX, LoaderCircle, Inbox, CloudOff,
} from "lucide-preact";
import { Input } from "../Input/Input.tsx";
import { ComponentChildren } from "preact";
import { TList } from "../../types/TList.ts";
import { Reload } from "../../utils/useReload.ts";
import { clsx } from "clsx";

interface ListProps<T> {
	columns: (Columns | null)[],
	baseUrl: string,
	line: (data: T) => ComponentChildren[]
	perPage?: number,
	reload?: Reload,
	filter?: string,
	action?: ComponentChildren,
	if?: boolean
}

type ListState = {
	sort: Record<string, Sort>,
	search: string,
	page: number
};

export function List<T>(props: ListProps<T>) {
	const key = `${props.baseUrl }?${ props.filter ?? ""}`;
	const memory = useListMemory<ListState>(key);
	return <ListView key={key} {...props} memory={memory}/>;
}

function ListView<T>(props: ListProps<T> & { memory: ReturnType<typeof useListMemory<ListState>> }) {
	const sortFilterColumns = useApi<TMetaData>(`${props.baseUrl}/meta-data`, [props.baseUrl], { if: props.if });
	const { memory } = props;
	const [sort, setSort] = useState(memory.initial?.sort ?? {});
	const [search, setSearch] = useState(memory.initial?.search ?? "");
	const [draft, setDraft] = useState(search);
	const [retry, setRetry] = useState(0);
	const [page, setPage] = useState(memory.initial?.page ?? 0);
	const panel = useRef<HTMLDivElement>(null);

	useEffect(() => {
		memory.save({
			sort,
			search,
			page,
		});
	}, [
		memory,
		sort,
		search,
		page,
	]);

	useEffect(() => {
		if (draft === search) { return; }
		const timer = setTimeout(() => {
			setPage(0);
			setSearch(draft);
		}, draft ? 240 : 0);
		return () => clearTimeout(timer);
	}, [draft, search]);

	function changePage(next: number) {
		setPage(next);
		panel.current?.scrollIntoView({
			block: "start",
			behavior: "instant",
		});
	}

	const setOrder = useCallback((col: string) => (order: "asc" | "desc" | "none") => {
		setPage(0);
		const tmp = {
			column: col,
			order,
		};
		const res = { ...sort };
		res[col] = tmp;
		setSort(res);
	}, [sort]);

	const orderQuery = useMemo(() => {
		const sortStrings = Object.values(sort)
			.filter(s => s.order !== "none")
			.map(s => `sort=${s.column}.${s.order}`);
		if (sortStrings.length > 0) {
			return `&${sortStrings.join("&")}`;
		} else {
			return "";
		}
	}, [sort]);

	const filterQuery = useMemo(() => {
		if (props.filter !== undefined && props.filter.length !== 0) {
			return `&${props.filter}`;
		} else {
			return "";
		}
	}, [props.filter]);

	const data = useApi<TList<T>>(
		`${props.baseUrl}?page=${page}&per_page=${props.perPage ?? 10}&query=${encodeURIComponent(search)}${orderQuery}${filterQuery}`,
		[
			props.baseUrl,
			props.perPage,
			page,
			search,
			orderQuery,
			props.reload,
			filterQuery,
			retry,
		],
		{ if: props.if },
	);

	useEffect(() => {
		const lastPage = Math.max(0, (data.data?.total_page ?? 1) - 1);
		if (page > lastPage && data.data) { setPage(lastPage); }
	}, [data.data, page]);

	// Keep the table height stable while a page or filter is loading. Old
	// rows cannot be activated and are dropped on failure or a scope change.
	const previous = useRef<TList<T> | undefined>(undefined);
	useEffect(() => {
		if (data.status !== 0 || props.if === false) { previous.current = data.data; }
	}, [data, props.if]);
	const busy = props.if !== false && (draft !== search || data.status === 0);
	const rows = data.data ?? (busy ? previous.current : undefined);

	const onPageChange = (e: { currentTarget: HTMLInputElement }) => {
		const p = parseInt(e.currentTarget.value);
		if (!isNaN(p) && p > 0 && p <= (data.data?.total_page ?? 1)) {
			changePage(p - 1);
		}
	};

	return (
		<div ref={panel} className={"ui-list flex flex-col grow min-w-0 gap-4"}>
			{ /* Toolbar */ }
			<div className={"list-toolbar flex flex-wrap items-center gap-3 justify-between"}>
				<Input
					value={draft} onInput={e => setDraft(e.currentTarget.value)}
					placeholder={"Rechercher…"} className={"w-full sm:w-72"} leftIcon={<SearchIcon size={16} />}
				/>
				<span className={"text-xs text-subtext-0 font-semibold tabular-nums mr-auto"} role={"status"}>
					{ busy ? "Recherche…" : rows && <>{ rows.total_data } résultat{ rows.total_data > 1 && "s" }</> }
				</span>
				<div className={"list-actions flex justify-end"}>
					{ props.action }
				</div>
			</div>


			{ /* Glass Table Container */ }
			<div
				aria-busy={busy}
				className={clsx(
					"list-panel relative overflow-hidden",
					"ui-glass-panel",
				)}
			>
				<div className={"overflow-x-auto"}>
					<table className={"w-full"}>
						<thead>
							<tr className={"border-b border-surface-1/20"}>
								{ props.columns.map((c) => {
									if (c === null) {
										return null;
									}
									const sortColumn = sortFilterColumns.data && Object.prototype.hasOwnProperty.call(sortFilterColumns.data, c.id) ? sort[c.id] ?? {
										column: c.id,
										order: "none" as const,
									} : undefined;
									if (c.visible !== false) {
										return (
											<Head
												sortable={sortColumn !== undefined}
												sort={sortColumn}
												setSortOrder={setOrder(c.id)}
												width={c.width}
											>
												{ c.name }
											</Head>
										);
									} else {
										return null;
									}
								}) }
							</tr>
						</thead>
						<tbody inert={busy || undefined} className={"divide-y divide-surface-1/10"}>
							{ rows?.data?.map(d =>
								<tr className={"group transition-colors hover:bg-surface-0/20"}>
									{ props.line(d).map((cell, i) => props.columns[i]?.visible !== false &&
										<ColumnLabel.Provider value={props.columns[i]?.name ?? ""}>{ cell }</ColumnLabel.Provider>) }
								</tr>) }
						</tbody>
					</table>
				</div>

				{ !rows?.data?.length &&
					<div role={"status"} className={"flex flex-col items-center text-center gap-3 p-8 text-sm"}>
						<div className={"empty-icon"}>
							{ data.status === 0 ? <LoaderCircle className={"animate-spin"}/> : !data.data ? <CloudOff/> : search ? <SearchX/> : <Inbox/> }
						</div>
						{ data.status === 0 ? "Chargement…" : !data.data ? "Chargement impossible." :
							search ? "Aucun résultat pour cette recherche." : "Aucun élément pour le moment." }
						{ data.status !== 0 && !data.data && <button className={"ui-trigger px-3 py-2"} onClick={() => setRetry(n => n + 1)}>Réessayer</button> }
						{ search && <button className={"ui-trigger px-3 py-2"} onClick={() => { setDraft(""); }}>Effacer la recherche</button> }
					</div> }
				{ (data.data?.total_page ?? 0) > 1 &&
				<div className={"px-4 sm:px-6 py-4 border-t border-surface-1/30 bg-surface-0/10 flex flex-col sm:flex-row sm:items-center justify-between gap-3"}>
					<p className={"text-sm text-subtext-1"}>
						Page{ " " }
						<input
							inputMode={"numeric"} className={"ui-control w-12 min-h-10 rounded-lg py-0.5 text-center"}
							aria-label={"Page"} value={page + 1}
							onInput={onPageChange}
						/>
						{ " " }sur <span className={"text-text font-medium"}>{ data.data?.total_page }</span>
					</p>
					<div className={"flex gap-2 w-full sm:w-auto"}>
						<button
							className={clsx(
								"px-4 py-1.5 rounded-lg text-sm transition-colors flex-1 sm:flex-none",
								page === 0 ?
									"ui-control ui-control-disabled opacity-50" :
									"ui-control hover:bg-surface-1/50",
							)}
							onClick={() => changePage(page - 1)}
							disabled={page === 0}
						>
							Précédent
						</button>
						<button
							className={clsx(
								"px-4 py-1.5 rounded-lg text-sm transition-colors flex-1 sm:flex-none",

								page >= (data.data?.total_page ?? 1) - 1 ?
									"ui-control ui-control-disabled opacity-50" :
									"bg-surface-2/40 border border-surface-2/60 text-text hover:bg-surface-2/60",
							)}
							onClick={() => changePage(page + 1)}
							disabled={page >= (data.data?.total_page ?? 1) - 1}
						>
							Suivant
						</button>
					</div>
				</div> }
			</div>
		</div>
	);
}

interface Columns {
	name: string,
	id: string,
	width?: string,
	visible?: boolean
}

interface TMetaData {[name: string]: string }

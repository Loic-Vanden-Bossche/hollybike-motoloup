import { Picture } from "../theme/Picture";
import { Payments } from "../voyage/Payments";
import { download } from "../club/shared";
import { apiResponseRaw } from "../utils/useApi";
import { toast } from "react-toastify";
/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import { euros } from "./eventValues.ts";
import { Card } from "../components/Card/Card.tsx";
import { useApi } from "../utils/useApi.ts";
import {
	Balance, modes,
} from "./ExpenseSharing.tsx";
import {
	ExpenseStatement, TExpense,
} from "../types/TExpense.ts";
import { Button } from "../components/Button/Button.tsx";
import {
	Dispatch, StateUpdater, useState,
} from "preact/hooks";
import { Modal } from "../components/Modal/Modal.tsx";
import { dateToFrenchString } from "../components/Calendar/InputCalendar.tsx";

import { DoReload } from "../utils/useReload.ts";
import {
	Pencil,
	ChevronDown, Eye,
} from "lucide-preact";
import { clsx } from "clsx";
import { ExpenseEditAddModal } from "./ExpenseEditAddModal.tsx";

interface EventExpenseProps {
	inlineSummary?: boolean,
	expenses?: TExpense[],
	day?: number,
	reload: boolean,
	eventId: number,
	doReload: DoReload
}

export function EventExpense(props: EventExpenseProps) {
	const {
		expenses, eventId, doReload,
	} = props;
	const statement = useApi<ExpenseStatement>(`/events/${eventId}/expenses/balance`, [props.reload], { parseDates: false });
	const [exporting, wait] = useState(false);
	async function exportCsv() {
		wait(true);
		try {
			const report = await apiResponseRaw(`/events/${eventId}/expenses/report`);
			if (!report.ok || !report.headers.get("content-type")?.startsWith("text/csv")) { throw Error(); }
			download(await report.blob(), `depenses-${eventId}.csv`);
		} catch { toast.error("Impossible de télécharger le rapport de dépenses."); } finally { wait(false); }
	}
	const [display, setDisplay] = useState(false);
	const [type, setType] = useState<"add" | "edit">("add");
	const [data, setData] = useState<TExpense>();
	const summary = statement.data ? <><Balance data={statement.data}/><Payments event={eventId} data={statement.data} reload={doReload}/></> :
		statement.status === 0 ? <p>Calcul des remboursements…</p> :
			<Button onClick={doReload}>Bilan indisponible · Réessayer</Button>;
	if (!expenses) {
		if (props.inlineSummary) { return <section aria-label="Mes remboursements">{ summary }</section>; }
		return <Card><h2 className={"text-xl font-bold mb-4"}>Mes remboursements</h2>{ summary }</Card>;
	}
	return (
		<Card className={"grow-[1] overflow-hidden flex flex-col"}>
			<div className={"flex flex-wrap gap-2 justify-between items-center mb-4"}>
				<h2 className={"text-xl font-bold tracking-tight"}>Dépenses</h2>
				{ expenses.length > 0 &&
					<Button tone="secondary" loading={exporting} onClick={exportCsv}>Exporter CSV</Button> }
				<Button
					disabled={!statement.data?.manager}
					onClick={() => {
						setDisplay(true);
						setType("add");
					}}
				>
					Ajouter
				</Button>
			</div>
			{ summary }
			<div className={"overflow-auto flex flex-col gap-1"}>
				{ !expenses.length && <p className={"text-sm text-subtext-0"}>Aucune dépense enregistrée.</p> }
				{ expenses.map(expense =>
					<Expense
						expense={expense}
						key={expense.id}
						setEditModalVisibility={setDisplay}
						statement={statement.data}
						setData={setData}
						setType={setType}
					/>) }
			</div>
			{ statement.data?.manager && <ExpenseEditAddModal
				statement={statement.data}
				day={props.day}
				type={type}
				setData={setData}
				visible={display}
				setVisible={setDisplay}
				eventId={eventId}
				doReload={doReload}
				data={data}
			/> }
		</Card>
	);
}

interface ExpenseProps {
	expense: TExpense,
	statement?: ExpenseStatement,
	setEditModalVisibility: Dispatch<StateUpdater<boolean>>,
	setData: Dispatch<StateUpdater<TExpense | undefined>>,
	setType: Dispatch<StateUpdater<"add" | "edit">>
}

function Expense(props: ExpenseProps) {
	const [visible, setVisible] = useState(false);
	const [modal, setModal] = useState(false);
	const { split } = props.expense;
	const name = (id: number) => props.statement?.members.find(m => m.id === id)?.name ?? `#${id}`;
	return (
		<div className={"p-3 rounded-xl bg-surface-0/30"}>
			<button className={"flex w-full justify-between items-center min-h-11 gap-2 text-left"} aria-expanded={visible} onClick={() => setVisible(!visible)}>
				<span className={"flex flex-wrap gap-3 items-center min-w-0"}>
					<span className={"text-sm font-semibold break-words min-w-0"}>{ props.expense.name }</span>
					<span className={"text-sm text-blue font-bold"}>{ (props.expense.amount / 100).toLocaleString("fr-FR", {
						style: "currency",
						currency: "EUR",
					}) }
					</span>
					<span className={"text-xs text-subtext-0"}>{ modes[split?.mode ?? "budget"] } · { dateToFrenchString(props.expense.date) }</span>
				</span>
				<ChevronDown size={16} className={clsx("shrink-0 transition-transform", visible && "rotate-180")}/>
			</button>
			{ visible &&
				<div className={"flex flex-wrap justify-between items-center gap-2 mt-2"}>
					<div className={"text-sm text-subtext-0 break-words min-w-0"}>
						{ props.expense.description && <p>{ props.expense.description }</p> }
						{ split?.service && <p>{ props.statement?.benefits?.find(b => b.id===split.service)?.name ?? "Prestation archivée" }</p> }
						{ split?.payer && <p className={"text-teal"}>Payé par { name(split.payer) }</p> }
						{ split?.shares?.map(s => <p key={s.user}>{ name(s.user) } · { euros(s.amount) }</p>) }
					</div>
					<div className={"flex gap-2"}>
						<button
							className={"icon-control"} disabled={!props.statement?.manager} aria-label={"Modifier la dépense"} onClick={() => {
								props.setData(props.expense);
								props.setType("edit");
								props.setEditModalVisibility(true);
							}}
						><Pencil/>
						</button>
						{ props.expense.proof && <button className={"icon-control"} aria-label={"Voir le justificatif"} onClick={() => setModal(true)}><Eye/></button> }
					</div>
				</div> }
			<Modal title={"Justificatif"} visible={modal} setVisible={setModal}>
				<Picture className={"rounded-xl"} alt={"Preuve d’achat"} src={props.expense.proof}/>
			</Modal>
		</div>
	);
}

/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import { Card } from "../components/Card/Card.tsx";
import { TExpense } from "../types/TExpense.ts";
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
	expenses: TExpense[],
	eventId: number,
	doReload: DoReload
}

export function EventExpense(props: EventExpenseProps) {
	const {
		expenses, eventId, doReload,
	} = props;
	const [display, setDisplay] = useState(false);
	const [type, setType] = useState<"add" | "edit">("add");
	const [data, setData] = useState<TExpense>();
	return (
		<Card className={"grow-[1] overflow-hidden flex flex-col"}>
			<div className={"flex justify-between items-center mb-4"}>
				<h2 className={"text-xl font-bold tracking-tight"}>Dépenses</h2>
				<Button
					onClick={() => {
						setDisplay(true);
						setType("add");
					}}
				>
					Ajouter
				</Button>
			</div>
			<div className={"overflow-auto flex flex-col gap-1"}>
				{ !expenses.length && <p className={"text-sm text-subtext-0"}>Aucune dépense enregistrée.</p> }
				{ expenses.map(expense =>
					<Expense
						expense={expense}
						key={expense.id}
						setEditModalVisibility={setDisplay}
						setData={setData}
						setType={setType}
					/>) }
			</div>
			<ExpenseEditAddModal
				type={type}
				setData={setData}
				visible={display}
				setVisible={setDisplay}
				eventId={eventId}
				doReload={doReload}
				data={data}
			/>
		</Card>
	);
}

interface ExpenseProps {
	expense: TExpense,
	setEditModalVisibility: Dispatch<StateUpdater<boolean>>,
	setData: Dispatch<StateUpdater<TExpense | undefined>>,
	setType: Dispatch<StateUpdater<"add" | "edit">>
}

function Expense(props: ExpenseProps) {
	const [visible, setVisible] = useState(false);
	const [modal, setModal] = useState(false);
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
					<span className={"text-xs text-subtext-0"}>{ dateToFrenchString(props.expense.date) }</span>
				</span>
				<ChevronDown size={16} className={clsx("shrink-0 transition-transform", visible && "rotate-180")}/>
			</button>
			{ visible &&
				<div className={"flex flex-wrap justify-between items-center gap-2 mt-2"}>
					<p className={"text-sm text-subtext-0 break-words min-w-0"}>{ props.expense.description }</p>
					<div className={"flex gap-2"}>
						<button
							className={"icon-control"} aria-label={"Modifier la dépense"} onClick={() => {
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
				<img className={"rounded-xl"} alt={"Preuve d’achat"} src={props.expense.proof}/>
			</Modal>
		</div>
	);
}

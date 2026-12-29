/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import {
	cents, euros,
} from "./eventValues.ts";
import {
	draftOf, SplitFields, toSplit,
} from "./ExpenseSharing.tsx";
import {
	ExpenseStatement, TExpense,
} from "../types/TExpense.ts";
import {
	Dispatch, StateUpdater, useLayoutEffect, useState,
} from "preact/hooks";
import { RedStar } from "../components/RedStar/RedStar.tsx";
import { Input } from "../components/Input/Input.tsx";
import { TextArea } from "../components/Input/TextArea.tsx";
import { InputCalendar } from "../components/Calendar/InputCalendar.tsx";
import { FileInput } from "../components/Input/FileInput.tsx";
import { Button } from "../components/Button/Button.tsx";

import { toast } from "react-toastify";
import { Modal } from "../components/Modal/Modal.tsx";
import { DoReload } from "../utils/useReload.ts";
import {
	api, apiRaw,
} from "../utils/useApi.ts";

interface ExpenseEditAddModalProps {
	type: "edit" | "add";
	data?: TExpense;
	statement: ExpenseStatement;
	day?: number;
	setData: Dispatch<StateUpdater<TExpense | undefined>>;
	visible: boolean;
	setVisible: Dispatch<StateUpdater<boolean>>;
	eventId: number;
	doReload: DoReload;
}

export function ExpenseEditAddModal(props: ExpenseEditAddModalProps) {
	const {
		eventId, visible, setVisible, data, type, doReload, setData,
	} = props;
	const [name, setName] = useState("");
	const [description, setDescription] = useState<string>();
	const [date, setDate] = useState<Date | undefined>(new Date());
	const [amount, setAmount] = useState("");
	const [proof, setProof] = useState<File | null>(null);
	const [draft, setDraft] = useState(draftOf());
	const [review, check] = useState(false);
	const [busy, setBusy] = useState(false);
	const [savedId, setSavedId] = useState<number>();
	useLayoutEffect(() => {
		if (!visible) {
			return;
		}
		const current = type === "edit" ? data : undefined;
		setName(current?.name ?? "");
		check(false);
		setDraft(draftOf(current?.split));
		setDescription(current?.description);
		setDate(current?.date ?? new Date());
		setAmount(current ? (current.amount / 100).toFixed(2) : "");
		setProof(null);
		setSavedId(current?.id);
	}, [
		visible,
		type,
		data,
	]);

	async function save() {
		if (busy) {
			return;
		}
		const value = cents(amount);
		if (!name.trim() || !value || !date) {
			return toast.warn("Vérifiez le nom, la date et le montant de la dépense.");
		}
		const split = toSplit(draft, value, props.statement);
		if (!split) {
			return toast.warn("Vérifiez le payeur, les bénéficiaires et le total des parts.");
		}
		if (!review && (split.mode !== "budget" || !!data?.split?.payer && savedId)) {
			check(true);
			return;
		}
		setBusy(true);
		try {
			const res = await api<TExpense>(savedId ? `/expenses/${savedId}` : "/expenses", {
				method: savedId ? "PATCH" : "POST",
				body: {
					name: name.trim(),
					description: description ?? "",
					date,
					amount: value,
					split,
					event: eventId,
				},
			});
			if (!res.data) {
				return toast.error(res.message ?? "Dépense non enregistrée");
			}
			setSavedId(res.data.id);
			if (proof) {
				const body = new FormData();
				body.append("proof", proof);
				const upload = await apiRaw(`/expenses/${res.data.id}/proof`, undefined, {
					method: "PUT",
					body,
				});
				if (upload.status !== 200) {
					doReload();
					return toast.warn("Dépense enregistrée. Réessayez l’envoi du justificatif.");
				}
			}
			doReload();
			setVisible(false);
			setData(undefined);
			toast.success("Dépense enregistrée");
		} finally {
			setBusy(false);
		}
	}
	const split = toSplit(draft, cents(amount) ?? 0, props.statement);
	const label = (id: number) => props.statement.members.find(m => m.id === id)?.name ?? `#${id}`;
	if (review) {
		const before = type === "edit" ? data?.split : undefined;
		const users = [...new Set([...before?.shares ?? [], ...split?.shares ?? []].map(s => s.user))];
		return (
			<Modal title="Vérifier la répartition" visible={visible} setVisible={setVisible}>
				<div className="hb-stack">
					<h3>
						{ name } · { euros(cents(amount) ?? 0) }
					</h3>
					{ !split ?
						<p role="alert">La liste des inscrits a changé. Vérifiez le payeur et les parts.</p> :
						<>
							<p>
								{ before?.payer && before.payer !== split.payer ? `Ancien payeur · ${label(before.payer)} — ` : "" }
								{ split.payer ? `Payé par ${label(split.payer)}` : "Budget de l’association" }
							</p>
							<div className="hb-item">
								{ users.map(id =>
									<div key={id} className="hb-between">
										<span>{ label(id) }</span>
										<strong>
											{ before && <>{ euros(before.shares?.find(s => s.user === id)?.amount ?? 0) } → </> }
											{ euros(split.shares?.find(s => s.user === id)?.amount ?? 0) }
										</strong>
									</div>) }
								{ split.payer &&
									<small>
										Total réparti · { euros(split.shares?.reduce((a, s) => a + s.amount, 0) ?? 0) } · Écart 0 €
									</small> }
								{ split.mode === "equal" &&
									<small>
										Les premiers bénéficiaires de la liste reçoivent chacun un centime supplémentaire si
										nécessaire.
									</small> }
							</div>
							<small>Les règlements déjà reçus resteront enregistrés.</small>
						</> }
					<div className="hb-row">
						<Button tone="secondary" disabled={busy} onClick={() => check(false)}>
							Corriger
						</Button>
						<Button disabled={!split} loading={busy} onClick={save}>
							Confirmer la dépense
						</Button>
					</div>
				</div>
			</Modal>
		);
	}
	return (
		<Modal
			title={type === "edit" ? "Modifier la dépense" : "Ajouter une dépense"}
			visible={visible}
			setVisible={setVisible}
		>
			<div className={"grid grid-cols-1 sm:grid-cols-2 items-center gap-3 mt-2"}>
				<p>
					Nom de la dépense <RedStar />
				</p>
				<Input value={name} onInput={e => setName(e.currentTarget.value)} placeholder={"Nom"} />
				<p>Description</p>
				<TextArea
					value={description}
					placeHolder={"Description"}
					onInput={e => setDescription(e.currentTarget.value === "" ? undefined : e.currentTarget.value)}
				/>
				<p>
					Date <RedStar />
				</p>
				<InputCalendar value={date} setValue={setDate} />
				<p>
					Montant (€) <RedStar />
				</p>
				<Input
					placeholder={"Somme"}
					type={"text"}
					value={amount}
					onInput={e => setAmount(e.currentTarget.value)}
				/>
				<SplitFields
					day={props.day}
					data={props.statement}
					draft={draft}
					setDraft={setDraft}
					total={cents(amount) ?? 0}
				/>
				<p>Justificatif</p>
				<FileInput value={proof} setValue={setProof} placeholder={"Choisir un fichier"} />
				<Button className={"sm:col-span-2 sm:justify-self-end"} loading={busy} onClick={save}>
					{ draft.mode !== "budget" || !!data?.split?.payer && savedId ?
						"Vérifier la répartition" :
						savedId ?
							"Enregistrer" :
							"Ajouter" }
				</Button>
			</div>
		</Modal>
	);
}

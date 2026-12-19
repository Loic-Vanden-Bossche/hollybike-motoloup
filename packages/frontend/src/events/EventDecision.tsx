import { ComponentChildren } from "preact";
import {
	useEffect, useRef, useState,
} from "preact/hooks";
import { Button } from "../components/Button/Button.tsx";
import { Modal } from "../components/Modal/Modal.tsx";

interface Request {
	title: string,
	action: string,
	description?: ComponentChildren,
	initial?: string,
	danger?: boolean
}

export function useEventDecision() {
	const [question, setQuestion] = useState<Request>();
	const resolve = useRef<((value?: string) => void) | undefined>(undefined);
	const [text, setText] = useState("");
	useEffect(() => () => resolve.current?.(), []);
	function ask(request: Request) {
		return new Promise<string | undefined>((done) => {
			resolve.current?.();
			resolve.current = done;
			setText(request.initial ?? "");
			setQuestion(request);
		});
	}
	function answer(value?: string) {
		resolve.current?.(value);
		resolve.current = undefined;
		setQuestion(undefined);
	}
	const editing = question?.initial !== undefined;
	const dialog = question &&
<Modal visible setVisible={() => answer()} title={question.title}>
	<form
		className={"grid gap-5 min-w-0"} onSubmit={(e) => {
			e.preventDefault();
			if (!editing || text.trim()) { answer(editing ? text.trim() : "ok"); }
		}}
	>
		{ question.description && <div className={"min-w-0 break-words space-y-3"}>{ question.description }</div> }
		{ editing &&
<label>Nom de l’étape
	<input
		className={"ui-control p-3 mt-2 w-full"} maxLength={100} required value={text}
		onInput={e => setText(e.currentTarget.value)}
	/>
</label> }
		<div className={"flex gap-3 justify-end flex-wrap"}>
			<Button type={"button"} tone={"secondary"} onClick={() => answer()}>Retour</Button>
			<Button type={"submit"} tone={question.danger ? "danger" : "primary"} disabled={editing && !text.trim()}>{ question.action }</Button>
		</div>
	</form>
</Modal>;
	return {
		ask,
		dialog,
	};
}

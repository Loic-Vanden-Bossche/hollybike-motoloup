/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import { clsx } from "clsx";
import { ComponentChildren } from "preact";
import { Card } from "../Card/Card.tsx";
import {
	useLayoutEffect, useRef,
} from "preact/hooks";
import { X } from "lucide-preact";

interface ModalProps {
	width?: string,
	children: ComponentChildren,
	visible: boolean,
	setVisible: (visible: boolean | ((prev: boolean) => boolean)) => void,
	title?: string
}

export function Modal(props: ModalProps) {
	const dialog = useRef<HTMLDialogElement>(null);

	useLayoutEffect(() => {
		const element = dialog.current;
		if (!element || !props.visible) { return; }
		const trigger = document.activeElement;
		element.showModal();
		return () => {
			element.close();
			if (trigger instanceof HTMLElement && trigger.isConnected) { trigger.focus({ preventScroll: true }); }
		};
	}, [props.visible]);

	return (
		<dialog
			ref={dialog} className={clsx("ride-dialog", props.width ?? "max-w-lg w-full")}
			aria-label={props.title ?? "Détails"}
			onCancel={(e) => { e.preventDefault(); props.setVisible(false); }}
			onClick={(e) => {
				e.stopPropagation();
				if (e.target === e.currentTarget) { props.setVisible(false); }
			}}
		>
			<Card className={"!p-5 sm:!p-7 max-h-[88dvh] overflow-y-auto"}>
				<div className={"flex gap-4 justify-between items-center mb-5"}>
					<h2 className={"text-xl font-bold"}>{ props.title }</h2>
					<button type={"button"} className={"icon-control"} aria-label={"Fermer"} onClick={() => props.setVisible(false)}>
						<X size={20}/>
					</button>
				</div>
				{ props.children }
			</Card>
		</dialog>
	);
}

/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import { ComponentChildren } from "preact";
import { clsx } from "clsx";
import { useMemo } from "preact/hooks";

export interface ButtonProps {
	onClick?: (e: MouseEvent) => void,
	children: ComponentChildren,
	className?: string,
	type?: "button" | "submit" | "reset",
	tone?: "primary" | "secondary" | "danger",
	loading?: boolean,
	disabled?: boolean
}

export function Button(props: ButtonProps) {
	const disabled = useMemo(() => props.disabled === true || props.loading === true, [props.disabled, props.loading]);
	return (
		<button
			disabled={disabled}
			aria-busy={props.loading}
			data-tone={props.tone ?? "primary"}
			type={props.type}
			onClick={props.onClick}
			className={
				clsx(
					"ui-button relative flex min-h-11 py-2 items-center justify-center gap-2 px-5 rounded-xl font-semibold text-sm border transition-all",
					"focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-blue/30",
					props.className,
					disabled ?
						"cursor-default bg-surface-1/20 text-subtext-0 border-surface-2/20" :
						"cursor-pointer active:scale-95",
				)
			}
		>
			<span className={clsx("inline-flex items-center justify-center gap-2", props.loading && "opacity-0")}>{ props.children }</span>
			{ props.loading === true &&
				<div aria-hidden={"true"} className={"absolute border-2 rounded-full h-4 w-4 animate-spin border-current border-b-transparent"}/> }
		</button>
	);
}

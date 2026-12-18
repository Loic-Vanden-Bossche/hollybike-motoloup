/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import {
	ComponentChildren, JSX,
} from "preact";
import { clsx } from "clsx";
import {
	ForwardedRef,
	forwardRef,
} from "react";

const inputTypes = {
	text: { type: "text" },
	email: { type: "email" },
	password: { type: "password" },
	number: { type: "number" },
} as const;

interface InputProps {
	onInput?: JSX.IntrinsicElements["input"]["onInput"],
	onFocusIn?: JSX.IntrinsicElements["input"]["onFocusIn"],
	onFocusOut?: JSX.IntrinsicElements["input"]["onFocusOut"],
	value: string,
	type?: keyof typeof inputTypes,
	placeholder?: string,
	id?: string,
	required?: boolean,
	autoComplete?: string,
	className?: string,
	leftIcon?: ComponentChildren
	rightIcon?: ComponentChildren,
	disabled?: boolean
}

export const Input = forwardRef((props: InputProps, ref: ForwardedRef<HTMLDivElement>) =>
	<div
		ref={ref}
		className={clsx("flex items-stretch", props.className)}
	>
		{ props.leftIcon &&
			<i className={"ui-control flex items-center rounded-r-none border-r-0 px-2.5"}>
				{ props.leftIcon }
			</i> }
		<input
			id={props.id}
			required={props.required} autoComplete={props.autoComplete}
			aria-label={props.id ? undefined : props.placeholder}
			disabled={props.disabled === true}
			onFocusIn={props.onFocusIn} onFocusOut={props.onFocusOut}
			value={props.value} onInput={props.onInput} {...inputTypes[props.type ?? "text"]} placeholder={props.placeholder}
			className={clsx(
				"ui-control min-w-0 w-full px-3 py-2.5",
				"disabled:border-surface-2/20 disabled:bg-surface-1/20 disabled:text-subtext-0 disabled:cursor-not-allowed",
				props.leftIcon && "border-l-0 rounded-l-none",
				props.rightIcon && "border-r-0 rounded-r-none",
			)}
		/>
		{ props.rightIcon &&
			<i className={"ui-control flex items-center rounded-l-none border-l-0 px-2.5"}>
				{ props.rightIcon }
			</i> }
	</div>);

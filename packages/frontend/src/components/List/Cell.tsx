/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import { useContext } from "preact/hooks";
import {
	ComponentChildren, createContext,
} from "preact";
import { clsx } from "clsx";

export const ColumnLabel = createContext("");

interface CellProps {
	children: ComponentChildren,
	key?: string | number,
	className?: string,
	onClick?: () => void
}

export function Cell(props: CellProps) {
	return (
		<td
			data-label={useContext(ColumnLabel)}
			tabIndex={props.onClick ? 0 : undefined}
			onKeyDown={(e) => {
				if (props.onClick && (e.key === "Enter" || e.key === " ")) {
					e.preventDefault();
					props.onClick();
				}
			}}
			onClick={props.onClick} className={clsx(
				"px-6 py-4 whitespace-nowrap text-sm",
				props.className,
			)}
			key={props.key}
		>
			{ props.children }
		</td>
	);
}

/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import {
	Button, ButtonProps,
} from "./Button.tsx";

export function ButtonDanger(props: ButtonProps) {
	return <Button {...props} tone={"danger"}/>;
}

/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import { ConfProps } from "./Conf.tsx";
import {
	Trash2, Eye, EyeOff,
} from "lucide-preact";
import { Card } from "../components/Card/Card.tsx";
import { useState } from "preact/hooks";
import { Input } from "../components/Input/Input.tsx";
import { RedStar } from "../components/RedStar/RedStar.tsx";

export function ConfSecurity(props: ConfProps) {
	const {
		conf, setConf,
	} = props;

	const [visiblePassword, setVisiblePassword] = useState(false);

	return (
		<Card>
			<div className={"flex justify-between items-center mb-4"}>
				<h2 className={"text-xl font-bold tracking-tight"}>Sécurité (obligatoire)</h2>
				<button
					type={"button"} className={"icon-control text-red shrink-0"} aria-label={"Vider les champs · Security"} onClick={() => setConf(prev => ({
						...prev,
						security: {},
					}))}
				><Trash2 size={18}/>
				</button>
			</div>
			<div className={"grid grid-cols-1 sm:grid-cols-2 gap-4 items-center"}>
				<label className={"text-sm font-medium text-subtext-1"} for={"ConfSecurity-1"}>Audience <RedStar/></label>
				<Input
					id={"ConfSecurity-1"}
					onInput={e => setConf(prev => ({
						...prev,
						security: {
							...prev?.security,
							audience: e.currentTarget.value,
						},
					}))} value={conf?.security?.audience ?? ""}
				/>
				<label className={"text-sm font-medium text-subtext-1"} for={"ConfSecurity-2"}>Domaine <RedStar/></label>
				<Input
					id={"ConfSecurity-2"}
					onInput={e => setConf(prev => ({
						...prev,
						security: {
							...prev?.security,
							domain: e.currentTarget.value,
						},
					}))} value={conf?.security?.domain ?? ""}
				/>
				<label className={"text-sm font-medium text-subtext-1"} for={"ConfSecurity-3"}>Realm <RedStar/></label>
				<Input
					id={"ConfSecurity-3"}
					onInput={e => setConf(prev => ({
						...prev,
						security: {
							...prev?.security,
							realm: e.currentTarget.value,
						},
					}))} value={conf?.security?.realm ?? ""}
				/>
				<label className={"text-sm font-medium text-subtext-1"} for={"ConfSecurity-4"}>Secret <RedStar/></label>
				<Input
					id={"ConfSecurity-4"}
					type={visiblePassword ? "text" : "password"}
					onInput={e => setConf(prev => (
						{
							...prev,
							security: {
								...prev?.security,
								secret: e.currentTarget.value,
							},
						}
					))}
					onFocusIn={(e) => {
						if (e.currentTarget.value === "******") {
							setConf(prev => (
								{
									...prev,
									security: {
										...prev?.security,
										secret: "",
									},
								}
							));
						}
					}}
					onFocusOut={(e) => {
						if (e.currentTarget.value === "" && props.baseConf?.db?.password === "******") {
							setConf(prev => (
								{
									...prev,
									security: {
										...prev?.security,
										secret: "******",
									},
								}
							));
						}
					}}
					value={conf?.security?.secret ?? ""}
					rightIcon={visiblePassword ?
						<button type={"button"} className={"icon-control"} aria-label={"Masquer la valeur"} onClick={() => setVisiblePassword(false)}><EyeOff/></button> :
						<button type={"button"} className={"icon-control"} aria-label={"Afficher la valeur"} onClick={() => setVisiblePassword(true)}><Eye/></button>}
				/>
			</div>
		</Card>
	);
}

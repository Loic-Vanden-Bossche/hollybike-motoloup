/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import { ConfProps } from "./Conf.tsx";
import {
	Trash2, Eye, EyeOff,
} from "lucide-preact";
import { Card } from "../components/Card/Card.tsx";
import { Input } from "../components/Input/Input.tsx";
import { useState } from "preact/hooks";

export function ConfSMTP(props: ConfProps) {
	const {
		conf, setConf,
	} = props;

	const [visiblePassword, setVisiblePassword] = useState(false);

	return (
		<Card>
			<div className={"flex justify-between items-center mb-4"}>
				<h2 className={"text-xl font-bold tracking-tight"}>SMTP</h2>
				<button
					type={"button"} className={"icon-control text-red shrink-0"} aria-label={"Vider les champs · SMTP"} onClick={() => setConf(prev => ({
						...prev,
						smtp: undefined,
					}))}
				><Trash2 size={18}/>
				</button>
			</div>
			<div className={"grid grid-cols-1 sm:grid-cols-2 gap-4 items-center"}>
				<label className={"text-sm font-medium text-subtext-1"} for={"ConfSMTP-1"}>URL</label>
				<Input
					id={"ConfSMTP-1"}
					onInput={e => setConf(prev => ({
						...prev,
						smtp: {
							...prev?.smtp,
							url: e.currentTarget.value,
						},
					}))} value={conf?.smtp?.url ?? ""}
				/>
				<label className={"text-sm font-medium text-subtext-1"} for={"ConfSMTP-2"}>Port</label>
				<Input
					id={"ConfSMTP-2"}
					type={"number"}
					onInput={e => setConf(prev => ({
						...prev,
						smtp: {
							...prev?.smtp,
							port: e.currentTarget.value.length > 0 ? parseInt(e.currentTarget.value) : undefined,
						},
					}))} value={conf?.smtp?.port?.toString() ?? ""}
				/>
				<label className={"text-sm font-medium text-subtext-1"} for={"ConfSMTP-3"}>Envoyeur</label>
				<Input
					id={"ConfSMTP-3"}
					onInput={e => setConf(prev => ({
						...prev,
						smtp: {
							...prev?.smtp,
							sender: e.currentTarget.value,
						},
					}))} value={conf?.smtp?.sender ?? ""}
				/>
				<label className={"text-sm font-medium text-subtext-1"} for={"ConfSMTP-4"}>Utilisateur</label>
				<Input
					id={"ConfSMTP-4"}
					onInput={e => setConf(prev => ({
						...prev,
						smtp: {
							...prev?.smtp,
							username: e.currentTarget.value,
						},
					}))} value={conf?.smtp?.username ?? ""}
				/>
				<label className={"text-sm font-medium text-subtext-1"} for={"ConfSMTP-5"}>Mot de passe</label>
				<Input
					id={"ConfSMTP-5"}
					type={visiblePassword ? "text" : "password"}
					onInput={e => setConf(prev => ({
						...prev,
						smtp: {
							...prev?.smtp,
							password: e.currentTarget.value,
						},
					}))} value={conf?.smtp?.password ?? ""}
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
					rightIcon={visiblePassword ?
						<button type={"button"} className={"icon-control"} aria-label={"Masquer la valeur"} onClick={() => setVisiblePassword(false)}><EyeOff/></button> :
						<button type={"button"} className={"icon-control"} aria-label={"Afficher la valeur"} onClick={() => setVisiblePassword(true)}><Eye/></button>}
				/>
			</div>
		</Card>
	);
}

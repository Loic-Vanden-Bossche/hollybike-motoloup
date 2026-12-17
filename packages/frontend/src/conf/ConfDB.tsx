/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import { Input } from "../components/Input/Input.tsx";
import { Card } from "../components/Card/Card.tsx";
import { ConfProps } from "./Conf.tsx";
import { useState } from "preact/hooks";
import {
	Trash2,
	Eye, EyeOff,
} from "lucide-preact";
import { RedStar } from "../components/RedStar/RedStar.tsx";

export function ConfDB(props: ConfProps) {
	const {
		conf, setConf,
	} = props;

	const [visiblePassword, setVisiblePassword] = useState(false);

	return (
		<Card>
			<div className={"flex justify-between items-center mb-4"}>
				<h2 className={"text-xl font-bold tracking-tight"}>Base de données (obligatoire)</h2>
				<button
					type={"button"} className={"icon-control text-red shrink-0"} aria-label={"Vider les champs · DB"} onClick={() => setConf(prev => ({
						...prev,
						db: {},
					}))}
				><Trash2 size={18}/>
				</button>
			</div>
			<div className={"grid grid-cols-1 sm:grid-cols-2 gap-4 items-center"}>
				<label className={"text-sm font-medium text-subtext-1"} for={"ConfDB-1"}>URL <RedStar/></label>
				<Input
					id={"ConfDB-1"}
					onInput={e => setConf(prev => (
						{
							...prev,
							db: {
								...prev?.db,
								url: e.currentTarget.value,
							},
						}
					))}
					value={conf?.db?.url ?? ""}
				/>
				<label className={"text-sm font-medium text-subtext-1"} for={"ConfDB-2"}>Nom d'utilisateur <RedStar/></label>
				<Input
					id={"ConfDB-2"}
					onInput={e => setConf(prev => (
						{
							...prev,
							db: {
								...prev?.db,
								username: e.currentTarget.value,
							},
						}
					))}
					value={conf?.db?.username ?? ""}
				/>
				<label className={"text-sm font-medium text-subtext-1"} for={"ConfDB-3"}>Mot de passe <RedStar/></label>
				<Input
					id={"ConfDB-3"}
					type={visiblePassword ? "text" : "password"}
					onInput={e => setConf(prev => (
						{
							...prev,
							db: {
								...prev?.db,
								password: e.currentTarget.value,
							},
						}
					))}
					onFocusIn={(e) => {
						if (e.currentTarget.value === "******") {
							setConf(prev => (
								{
									...prev,
									db: {
										...prev?.db,
										password: "",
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
									db: {
										...prev?.db,
										password: "******",
									},
								}
							));
						}
					}}
					value={conf?.db?.password ?? ""}
					rightIcon={visiblePassword ?
						<button type={"button"} className={"icon-control"} aria-label={"Masquer la valeur"} onClick={() => setVisiblePassword(false)}><EyeOff/></button> :
						<button type={"button"} className={"icon-control"} aria-label={"Afficher la valeur"} onClick={() => setVisiblePassword(true)}><Eye/></button>}
				/>
			</div>
		</Card>
	);
}

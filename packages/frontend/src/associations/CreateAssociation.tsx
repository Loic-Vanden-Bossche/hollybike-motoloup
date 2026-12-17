/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import { Card } from "../components/Card/Card.tsx";
import { Input } from "../components/Input/Input.tsx";
import { Button } from "../components/Button/Button.tsx";
import { useState } from "preact/hooks";
import {
	dummyNewAsso, TNewAsso,
} from "../types/TNewAsso.ts";
import { api } from "../utils/useApi.ts";
import { useNavigate } from "react-router-dom";
import { toast } from "react-toastify";
import { TAssociation } from "../types/TAssociation.ts";
import { RedStar } from "../components/RedStar/RedStar.tsx";

export function CreateAssociation() {
	const navigate = useNavigate();
	const [newAsso, setNewAsso] = useState<TNewAsso>(dummyNewAsso);
	return (
		<div>
			<Card className={"ride-form grid grid-cols-1 sm:grid-cols-2 gap-4 items-center"}>
				<p className={"text-sm font-medium text-subtext-1"}>Nom de l'association <RedStar/></p>
				<Input
					placeholder={"Nom de l’association"} value={newAsso.name} onInput={e => setNewAsso(prev => ({
						...prev,
						name: e.currentTarget.value,
					}))}
				/>
				<Button
					disabled={newAsso.name === ""}
					className={"sm:col-span-2 sm:justify-self-end"} onClick={() => {
						api<TAssociation>("/associations", {
							method: "POST",
							body: newAsso,
						}).then((res) => {
							if (res.status === 201) {
								toast("Association créée", { type: "success" });
								navigate(`/associations/${res.data?.id}`);
							} else if (res.status === 409) {
								toast(res.message, { type: "warning" });
							} else {
								toast(`Erreur: ${ res.message}`, { type: "error" });
							}
						});
					}}
				>
					Créer
				</Button>
			</Card>
		</div>
	);
}

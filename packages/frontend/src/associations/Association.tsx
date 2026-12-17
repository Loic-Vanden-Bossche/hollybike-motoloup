/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import {
	useNavigate, useParams,
} from "react-router-dom";
import {
	api, apiRaw, useApi,
} from "../utils/useApi.ts";
import {
	dummyAssociation, TAssociation,
} from "../types/TAssociation.ts";
import { useSideBar } from "../sidebar/useSideBar.tsx";
import {
	useEffect, useMemo, useState,
} from "preact/hooks";
import { Card } from "../components/Card/Card.tsx";
import { Input } from "../components/Input/Input.tsx";
import { Select } from "../components/Select/Select.tsx";
import { Button } from "../components/Button/Button.tsx";
import { useUser } from "../user/useUser.tsx";
import { toast } from "react-toastify";
import { FileInput } from "../components/Input/FileInput.tsx";
import { useReload } from "../utils/useReload.ts";
import { AssociationData } from "./AssociationData.tsx";
import { Report } from "./Report.tsx";
import { ButtonDanger } from "../components/Button/ButtonDanger.tsx";
import { Modal } from "../components/Modal/Modal.tsx";
import { EUserScope } from "../types/EUserScope.ts";
import {
	EAssociationStatus, EAssociationStatusOptions,
} from "../types/EAssociationStatus.ts";
import { completeOnboardingStep } from "../home/onboardingActions.ts";

export function Association() {
	const { user } = useUser();

	const { id } = useParams();
	const isAssociationIdValid = useMemo(() => id !== undefined && /^[0-9]+$/.test(id), [id]);

	const {
		reload, doReload,
	} = useReload();

	const association = useApi<TAssociation>(`/associations/${id}`, [reload], { if: isAssociationIdValid });

	const [associationData, setAssociationData] = useState(dummyAssociation);

	const { setAssociation } = useSideBar();

	const [file, setFile] = useState<File|null>(null);

	const [visible, setVisible] = useState(false);

	const navigate = useNavigate();

	useEffect(() => {
		if (association.data) {
			setAssociation(association.data);
			setAssociationData(association.data);
		}
	}, [association, setAssociation]);

	useEffect(() => {
		if (!isAssociationIdValid) {
			navigate("/not-found", { replace: true });
		}
	}, [isAssociationIdValid, navigate]);

	useEffect(() => {
		if (association.status === 404 || association.status === 400) {
			navigate("/not-found", { replace: true });
		}
	}, [association.status, navigate]);

	if (!isAssociationIdValid || association.status === 404 || association.status === 400) {
		return null;
	}

	return (
		<div className={"w-full grid grid-cols-1 lg:grid-cols-2 gap-4 sm:gap-6"}>
			<Card>
				<form className={"grid grid-cols-1 sm:grid-cols-2 gap-4 items-center"} onSubmit={e => e.preventDefault()}>
					<p className={"text-sm font-medium text-subtext-1"}>Nom de l'association</p>
					<Input
						placeholder={"Nom de l’association"} value={associationData?.name} onInput={(e) => {
							setAssociationData(prev => ({
								...prev,
								name: e.currentTarget.value,
							}));
						}}
					/>
					<p className={"text-sm font-medium text-subtext-1"}>Statut</p>
					<Select
						label={"Statut"}
						disabled={user?.scope !== EUserScope.Root}
						value={associationData?.status}
						options={EAssociationStatusOptions}
						default={associationData?.status}
						onChange={v => setAssociationData(prev => ({
							...prev,
							status: v as EAssociationStatus,
						}))}
					/>
					<p className={"text-sm font-medium text-subtext-1"}>Nouvelle image</p>
					<FileInput value={file} setValue={setFile} placeholder={"Nouvelle image"}/>
					<p className={"text-sm font-medium text-subtext-1"}>Image</p>
					{ associationData.picture ?
						<img className={"max-h-40 rounded-xl"} alt={"Logo de l'association"} src={association.data?.picture}/> :
						"Aucune image" }
					<Button
						type={"submit"}
						className={"justify-self-center col-span-1 sm:col-span-2 w-full sm:w-auto"}
						onClick={() => {
							const url = user?.scope !== EUserScope.Root ? "/associations/me" : `/associations/${associationData.id}`;
							api<TAssociation>(url, {
								method: "PATCH",
								body: associationData,
							}).then((res) => {
								if (res.status === 200 && res.data) {
									setAssociationData(res.data);
									if (associationData.id === user?.association?.id) {
										completeOnboardingStep("update_association");
									}
									if (file !== null) {
										const fd = new FormData();
										fd.append("file", file);
										apiRaw("/associations/me/picture", undefined, {
											method: "PATCH",
											body: fd,
										}).then((res) => {
											if (res.status === 200) {
												toast("Association mise à jour", { type: "success" });
												doReload();
											} else {
												toast(`Erreur à la mise à jour de l'image, ${res.message}`, { type: "warning" });
												doReload();
											}
										});
									} else {
										toast("Association mise à jour", { type: "success" });
									}
								} else if (res.status === 409) {
									toast("Ce nom d'association est déjà utilisé", { type: "warning" });
								} else {
									toast(`Erreur: ${res.message}`, { type: "error" });
								}
							});
						}}
					>
						Sauvegarder
					</Button>
				</form>
			</Card>
			<AssociationData association={association.data}/>
			<Report association={association.data ?? dummyAssociation}/>
			{ user?.scope === EUserScope.Root &&
			<Card className={"!border-red/30 flex flex-col sm:flex-row justify-between items-stretch sm:items-center gap-3 lg:col-span-2"}>
				<p className={"text-sm font-medium text-red"}>Zone de danger</p>
				<ButtonDanger className={"w-full sm:w-auto"} onClick={() => { setVisible(true); }}>
					Supprimer
				</ButtonDanger>
				<Modal
					visible={visible}
					width={"xl:w-2/5"}
					setVisible={setVisible}
					title={`Supprimer l'association ${association.data?.name}`}
				>
					<div className={"flex flex-col sm:flex-row gap-3 sm:justify-between"}>
						<ButtonDanger
							className={"w-full sm:w-auto"}
							onClick={() => {
								api(`/associations/${association.data?.id}`, { method: "DELETE" }).then((res) => {
									if (res.status === 200) {
										toast("Association supprimé", { type: "success" });
										navigate("/associations");
									} else {
										toast(res.message, { type: "error" });
									}
								});
							}}
						>
							Oui, supprimer
						</ButtonDanger>
						<Button tone={"secondary"} className={"w-full sm:w-auto"} onClick={() => { setVisible(false); }}>
							Annuler
						</Button>
					</div>
				</Modal>
			</Card> }
		</div>
	);
}

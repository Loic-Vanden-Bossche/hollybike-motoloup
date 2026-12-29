/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import {
	Navigate, useNavigate, useParams,
} from "react-router-dom";
import {
	api, useApi,
} from "../utils/useApi.ts";
import { TAssociation } from "../types/TAssociation.ts";
import { useConfMode } from "../utils/useConfMode.tsx";
import { useSideBar } from "../sidebar/useSideBar.tsx";
import {
	useEffect, useState,
} from "preact/hooks";
import { Card } from "../components/Card/Card.tsx";
import { Input } from "../components/Input/Input.tsx";
import { Select } from "../components/Select/Select.tsx";
import { Button } from "../components/Button/Button.tsx";
import { useUser } from "../user/useUser.tsx";
import { toast } from "react-toastify";
import { SectionsPanel } from "../club/SectionsPanel";
import { ClubIdentity } from "./ClubIdentity";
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
import {
	Feedback, problem,
} from "../club/shared.tsx";

export function Association() {
	const { id } = useParams();
	const valid = id !== undefined && /^[0-9]+$/.test(id);
	const {
		reload, doReload,
	} = useReload();
	const association = useApi<TAssociation>(`/associations/${id}`, [reload], { if: valid });
	const { setAssociation } = useSideBar();

	useEffect(() => {
		setAssociation(association.data);
	}, [association.data, setAssociation]);

	if (!valid || association.status === 404 || association.status === 400) {
		return <Navigate to="/not-found" replace/>;
	}
	if (!association.data || association.data.id !== Number(id)) {
		return <Feedback status={association.status} retry={doReload}/>;
	}
	return <AssociationDetails key={association.data.id} club={association.data} reload={doReload}/>;
}

function AssociationDetails({
	club, reload,
}: {
	club: TAssociation,
	reload: () => void
}) {
	const {
		user, fetchUser,
	} = useUser();
	const root = user?.scope === EUserScope.Root;
	const {
		onPremise, installationStatus, reloadConfMode,
	} = useConfMode();
	const manageStatus = root && onPremise === false;
	const own = user?.association.id === club.id;
	const canEdit = manageStatus || own && (user?.scope === EUserScope.Admin || root && onPremise === true);
	const [name, setName] = useState(club.name);
	const [status, setStatus] = useState(club.status);
	const [saving, setSaving] = useState(false);
	const [deleting, setDeleting] = useState(false);
	const [visible, setVisible] = useState(false);
	const navigate = useNavigate();

	async function save() {
		if (saving || deleting || !name.trim() || !canEdit) { return; }
		setSaving(true);
		const endpoint = manageStatus ? `/associations/${club.id}` : "/associations/me";
		const response = await api<TAssociation>(endpoint, {
			method: "PATCH",
			body: {
				name: name.trim(),
				status: manageStatus ? status : undefined,
			},
		});
		setSaving(false);
		if (!response.data) {
			toast.error(response.status === 409 ? "Ce nom d’association est déjà utilisé." : problem(response.status));
			return;
		}
		setName(response.data.name);
		setStatus(response.data.status);
		if (own) {
			void completeOnboardingStep("update_association");
			void fetchUser();
		}
		toast.success("Association mise à jour");
		reload();
	}

	async function remove() {
		if (deleting || !manageStatus) { return; }
		setDeleting(true);
		const response = await api(`/associations/${club.id}`, { method: "DELETE" });
		setDeleting(false);
		setVisible(false);
		if (response.status === 200) {
			toast.success("Association supprimée");
			navigate("/associations");
		} else {
			toast.error(problem(response.status));
		}
	}

	return (
		<div className="w-full grid grid-cols-1 lg:grid-cols-2 gap-4 sm:gap-6">
			<ClubIdentity club={club} reload={reload}/>
			{ own && <SectionsPanel club={club.id}/> }
			<Card>
				<form
					className="grid grid-cols-1 sm:grid-cols-2 gap-4 items-center"
					onSubmit={(e) => {
						e.preventDefault();
						void save();
					}}
				>
					<label className="text-sm font-medium text-subtext-1" htmlFor="association-name">Nom de l’association</label>
					<Input
						id="association-name" value={name} onInput={e => setName(e.currentTarget.value)}
						required disabled={!canEdit || saving || deleting}
					/>
					<p className="text-sm font-medium text-subtext-1">Statut</p>
					<Select
						label="Statut" disabled={!manageStatus || saving || deleting} value={status} options={EAssociationStatusOptions}
						onChange={v => setStatus(v as EAssociationStatus)}
					/>
					<Button
						type="submit" className="justify-self-center sm:col-span-2 w-full sm:w-auto"
						loading={saving} disabled={!name.trim() || !canEdit || deleting}
					>Sauvegarder
					</Button>
				</form>
				{ root && onPremise === undefined && <Feedback status={installationStatus} retry={reloadConfMode}/> }
			</Card>
			<AssociationData association={club}/>
			<Report association={club}/>
			{ manageStatus &&
				<Card className="!border-red/30 flex flex-col sm:flex-row justify-between items-stretch sm:items-center gap-3 lg:col-span-2">
					<p className="text-sm font-medium text-red">Zone de danger</p>
					<ButtonDanger className="w-full sm:w-auto" disabled={saving || deleting} onClick={() => setVisible(true)}>
						Supprimer
					</ButtonDanger>
					<Modal
						visible={visible} width="xl:w-2/5" setVisible={setVisible}
						title={`Supprimer l’association ${club.name}`}
					>
						<div className="flex flex-col sm:flex-row gap-3 sm:justify-between">
							<ButtonDanger className="w-full sm:w-auto" loading={deleting} onClick={remove}>
								Oui, supprimer
							</ButtonDanger>
							<Button tone="secondary" className="w-full sm:w-auto" disabled={deleting} onClick={() => setVisible(false)}>
								Annuler
							</Button>
						</div>
					</Modal>
				</Card> }
		</div>
	);
}

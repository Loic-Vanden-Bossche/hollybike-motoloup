/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import {
	useEffect, useMemo, useState,
} from "preact/hooks";
import { TInvitationCreation } from "../types/TInvitationCreation.ts";
import { Input } from "../components/Input/Input.tsx";
import { useUser } from "../user/useUser.tsx";
import { Button } from "../components/Button/Button.tsx";
import { useNavigate } from "react-router-dom";
import { TInvitation } from "../types/TInvitation.ts";
import {
	api, useApi,
} from "../utils/useApi.ts";
import { Card } from "../components/Card/Card.tsx";
import { toast } from "react-toastify";
import {
	Option, Select,
} from "../components/Select/Select.tsx";
import { TAssociation } from "../types/TAssociation.ts";
import { TList } from "../types/TList.ts";
import {
	EUserScope, scopes, scopesName,
} from "../types/EUserScope.ts";
import { RedStar } from "../components/RedStar/RedStar.tsx";
import { completeOnboardingStep } from "../home/onboardingActions.ts";

const expirationOptions: Option[] = [
	{
		name: "Dans 1 heure",
		value: 1,
	},
	{
		name: "Dans 6 heures",
		value: 6,
	},
	{
		name: "Dans 1 jour",
		value: 24,
	},
	{
		name: "Dans 1 mois",
		value: -1,
	},
	{
		name: "Jamais",
		value: 0,
	},
];

function getDate(hours: number) {
	if (hours === 0) { return undefined; } else if (hours === -1) {
		const now = new Date();
		now.setMonth(now.getMonth() + 1);
		return now;
	} else {
		const now = new Date();
		now.setHours(now.getHours() + hours);
		return now;
	}
}

export function CreateInvitation() {
	const { user } = useUser();

	const [invitation, setInvitation] = useState<TInvitationCreation>({
		role: "User",
		label: "",
	});

	const navigate = useNavigate();

	const [saving, setSaving] = useState(false);
	const [total, setTotal] = useState(20);

	const associations = useApi<TList<TAssociation>>(
		`/associations?per_page=${total}`,
		[],
		{ if: user?.scope === EUserScope.Root },
	);

	const options: Option[] | undefined = useMemo(() => associations.data?.data?.map(a => ({
		name: a.name,
		value: a.id,
	})), [associations]);

	useEffect(() => {
		if (associations.data?.total_data !== undefined) { setTotal(associations.data?.total_data); }
	}, [associations.data?.total_data]);

	const [expire, setExpire] = useState<number>(1);

	useEffect(() => {
		setInvitation(prev => ({
			...prev,
			expiration: getDate(expire)?.toISOString(),
		}));
	}, [expire]);

	const scopeOptions: Option[] = useMemo(() =>
		scopes.filter(s => user?.scope === EUserScope.Root || s !== "Root").map(s => ({
			name: scopesName[s],
			value: s,
		})), [user]);

	return (
		<div>
			<Card className={"ride-form grid grid-cols-1 sm:grid-cols-2 gap-4 items-center"}>
				<div className={"sm:col-span-2"}>
					<span className={"ride-kicker"}>Association</span>
					<h2 className={"text-xl font-bold mt-1"}>Inviter des membres</h2>
					<p className={"text-sm text-subtext-1 mt-1"}>Partagez le lien ou le QR code après la création.</p>
				</div>
				<label for={"invite-name"}>Nom de l’invitation <span aria-hidden={"true"}><RedStar/></span></label>
				<Input
					id={"invite-name"} placeholder={"Ex. Nouveaux membres"} value={invitation.label}
					onInput={e => setInvitation(prev => ({
						...prev,
						label: e.currentTarget.value,
					}))}
				/>
				<p className={"text-sm font-medium text-subtext-1"}>Rôle <RedStar/></p>
				<Select
					label={"Rôle"}
					default={invitation.role}
					value={invitation.role} onChange={v => setInvitation(prev => ({
						...prev,
						role: v as EUserScope,
					}))}
					options={scopeOptions}
				/>
				<p className={"text-sm font-medium text-subtext-1"}>Expiration</p>
				<Select
					label={"Expiration"}
					default={expire}
					value={expire} onChange={v => setExpire(parseInt((v ?? "0").toString()))}
					options={expirationOptions}
				/>
				<p className={"text-sm font-medium text-subtext-1"}>Nombre maximal d’utilisations</p>
				<Input
					placeholder={"Utilisations max"}
					type={"number"}
					value={invitation.maxUses?.toString() ?? ""} onInput={e => setInvitation(prev => ({
						...prev,
						maxUses: e.currentTarget.value === "" ? undefined : parseInt(e.currentTarget.value),
					}))}
				/>
				{ user?.scope === "Root" &&
				<>
					<p className={"text-sm font-medium text-subtext-1"}>Association <RedStar/></p>
					<Select
						label={"Association"}
						options={options ?? []}
						searchable={(associations.data?.total_data ?? 0) > 5}
						value={invitation.association}
						onChange={v => setInvitation(prev => ({
							...prev,
							association: v as number,
						}))}
					/>
				</> }
				<Button
					loading={saving}
					disabled={!invitation.label.trim() || invitation.maxUses !== undefined && !(invitation.maxUses > 0) || user?.scope === EUserScope.Root && invitation.association === undefined}
					className={"sm:col-span-2 sm:justify-self-end"}
					onClick={() => {
						setSaving(true);
						api<TInvitation>("/invitation", {
							method: "POST",
							body: invitation,
						}).then((res) => {
							if (res.status === 200) {
								if (
									user?.association?.id !== undefined &&
									(invitation.association === undefined || invitation.association === user.association.id)
								) {
									completeOnboardingStep("create_invitation");
								}
								navigate(user?.scope === EUserScope.Admin && user.association ? `/associations/${user.association.id}/invitations` : "/invitations", { replace: true });
							} else if (res.status === 404) {
								toast("L'association n'existe pas/plus", { type: "warning" });
							} else if (res.status === 409) {
								toast(res.message, { type: "warning" });
							} else {
								toast(res.message, { type: "error" });
							}
						}).finally(() => setSaving(false));
					}}
				>
					Créer
				</Button>
			</Card>
		</div>
	);
}

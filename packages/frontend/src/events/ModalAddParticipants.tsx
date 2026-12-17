/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import {
	Dispatch, StateUpdater, useCallback, useState,
} from "preact/hooks";
import { Modal } from "../components/Modal/Modal.tsx";
import { TUserPartial } from "../types/TUserPartial.ts";
import { List } from "../components/List/List.tsx";
import { Cell } from "../components/List/Cell.tsx";
import { CheckBox } from "../components/CheckBox.tsx";
import { Button } from "../components/Button/Button.tsx";
import { api } from "../utils/useApi.ts";
import { DoReload } from "../utils/useReload.ts";
import { toast } from "react-toastify";
import { EUserScopeToString } from "../types/EUserScope.ts";

interface ModalAddParticipantsProps {
	visible: boolean,
	setVisible: Dispatch<StateUpdater<boolean>>,
	eventId: number,
	doReload: DoReload
}

export function ModalAddParticipants(props: ModalAddParticipantsProps) {
	const [busy, setBusy] = useState(false);
	const [userIds, setUserIds] = useState<number[]>([]);
	const addCandidates = useCallback(() => {
		if (busy || !userIds.length) { return; }
		setBusy(true);
		api(`/events/${props.eventId}/participations/add-users`, {
			method: "POST",
			if: props.eventId !== -1,
			body: { userIds: userIds },
		}).then((res) => {
			if (res.status === 200) {
				toast("Participants ajoutés", { type: "success" });
				props.doReload();
				props.setVisible(false);
				setUserIds([]);
			} else {
				toast(res.message, { type: "error" });
			}
		}).finally(() => setBusy(false));
	}, [
		busy,
		props.eventId,
		userIds,
		setUserIds,
		toast,
		props.doReload,
		props.setVisible,
	]);

	return (
		<Modal title={"Ajouter des participants"} visible={props.visible} setVisible={props.setVisible}>
			<div className={"mt-4"}>
				<List
					action={<Button loading={busy} disabled={!userIds.length} onClick={addCandidates}>Ajouter{ !!userIds.length && ` (${userIds.length})` }</Button>}
					if={props.eventId !== -1}
					columns={[
						{
							name: "Nom d’utilisateur",
							id: "username",
						},
						{
							name: "Rôle",
							id: "scope",
						},
						{
							name: "Fonction",
							id: "role",
						},
						{
							name: "Sélection",
							id: "selection",
						},
					]}
					baseUrl={`/events/${props.eventId}/participations/candidates`}
					line={(u: TUserPartial) => [
						<Cell>{ u.username }</Cell>,
						<Cell>{ EUserScopeToString(u.scope) }</Cell>,
						<Cell>{ u.role }</Cell>,
						<Cell>{ u.event_role == null ? <CheckBox
							label={`Ajouter ${u.username}`}
							checked={userIds.includes(u.id)}
							toggle={() => {
								let tmp = [...userIds];
								if (userIds.includes(u.id)) {
									tmp = tmp.filter(id => u.id !== id);
								} else {
									tmp.push(u.id);
								}
								setUserIds(tmp);
							}}
						/> : undefined }
						</Cell>,
					]}
				/>
			</div>
		</Modal>
	);
}

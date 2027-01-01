/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import { inviteForRide } from "../portal/model";
import { useSideBar } from "../sidebar/useSideBar.tsx";
import { TInvitation } from "../types/TInvitation.ts";
import { List } from "../components/List/List.tsx";
import { Cell } from "../components/List/Cell.tsx";
import { Button } from "../components/Button/Button.tsx";
import {
	Link, useNavigate, useParams, useSearchParams,
} from "react-router-dom";
import {
	CheckCircle, LinkIcon, Mail,
} from "lucide-preact";
import {
	api, useApi,
} from "../utils/useApi.ts";
import { useReload } from "../utils/useReload.ts";
import {
	useEffect, useMemo, useState,
} from "preact/hooks";
import { TAssociation } from "../types/TAssociation.ts";
import { toast } from "react-toastify";
import {
	dateToFrenchString, timeToFrenchString,
} from "../components/Calendar/InputCalendar.tsx";
import { QRCodeScanner } from "../icons/QRCodeScanner.tsx";
import { ContentCopy } from "../icons/ContentCopy.tsx";
import { Modal } from "../components/Modal/Modal.tsx";
import {
	QRCodeCanvas, QRCodeSVG,
} from "qrcode.react";
import { useRef } from "react";
import { Input } from "../components/Input/Input.tsx";
import { useUser } from "../user/useUser.tsx";
import {
	EUserScope, EUserScopeToString,
} from "../types/EUserScope.ts";
import { Card } from "../components/Card/Card.tsx";
import { Download } from "../icons/Download.tsx";
import { clubTheme } from "../theme/palette";
import { stillMark } from "../theme/Brand";

export function ListInvitations() {
	const { setAssociation } = useSideBar();

	const { user } = useUser();
	const { id } = useParams();
	const [params]=useSearchParams();
	const event = Number(params.get("event"));
	const target = Number.isSafeInteger(event) && event > 0 ? event : undefined;
	const sharing = (link:string) => inviteForRide(link, location.origin, target);
	const scopeId = id ?? (user?.scope === EUserScope.Admin ? user.association?.id : undefined);
	const isAssociationIdValid = useMemo(() => id === undefined || /^[0-9]+$/.test(id), [id]);
	const navigate = useNavigate();

	useEffect(() => {
		if (!isAssociationIdValid) {
			navigate("/not-found", { replace: true });
			return;
		}

		if (id) {
			api<TAssociation>(`/associations/${id}`).then((res) => {
				if (res.status === 200 && res.data !== null && res.data !== undefined) {
					setAssociation(res.data);
				} else if (res.status === 404 || res.status === 400) {
					navigate("/not-found", { replace: true });
				}
			});
		} else {
			setAssociation(undefined);
		}
	}, [
		id,
		setAssociation,
		isAssociationIdValid,
		navigate,
	]);

	const {
		reload, doReload,
	} = useReload();

	const url = scopeId !== undefined ? `/associations/${scopeId}/invitations` : "/invitation";
	const smtp = useApi("/smtp");

	const [qrCode, setQrCode] = useState("");
	const [modalQrCode, setModalQrCode] = useState(false);
	const [qrClub, setQrClub] = useState<TAssociation>();
	const [qrLogo, setQrLogo] = useState<string>();
	const qrBrand = qrClub?.brand ?? (qrClub?.id === user?.association.id ? user?.association.brand : undefined);
	const qrColors = useMemo(() => clubTheme(false, qrBrand).maps?.light, [qrBrand]);
	const logo = qrLogo ?? (qrColors ? stillMark(qrColors) : "/logo.png?v=virage");
	useEffect(() => {
		const url = qrClub?.picture || qrClub?.brand?.images?.darkLogo;
		if (!modalQrCode || !url) { return; }
		// A signed image on a different host must not taint the downloadable QR canvas.
		const request = new AbortController();
		let objectUrl: string | undefined;
		fetch(url, {
			credentials: "omit",
			signal: request.signal,
		}).then(async (response) => {
			if (!response.ok) { return; }
			const file = await response.blob();
			if (!request.signal.aborted) {
				objectUrl = URL.createObjectURL(file);
				setQrLogo(objectUrl);
			}
		}).catch(() => undefined);
		return () => {
			request.abort();
			if (objectUrl) { URL.revokeObjectURL(objectUrl); }
		};
	}, [qrClub, modalQrCode]);
	const [modalMail, setModalMail] = useState(false);
	const [mail, setMail] = useState("");
	const [invitation, setInvitation] = useState(-1);
	const canvasRef = useRef<HTMLDivElement>(null);
	const downLoadQrCode = useRef<HTMLAnchorElement>(null);

	const filter = scopeId === undefined ? "status=neq:-1" : `association=eq:${scopeId}&status=neq:-1`;

	if (!isAssociationIdValid || !user) {
		return null;
	}

	return (
		<>
			<Card>
				{ target && <p className="hb-item mb-4">Le lien copié et le code QR ouvriront la sortie n° { target } après adhésion. L’inscription reste volontaire.</p> }
				<List
					reload={reload}
					filter={filter}
					columns={[
						{
							name: "Lien",
							id: "link",
							width: "90px",
						},
						{
							name: "Désactiver",
							id: "",
							width: "150px",
						},
						{
							name: "Nom",
							id: "label",
						},
						{
							name: "Rôle",
							id: "name",
						},
						{
							name: "Utilisations",
							id: "uses",
						},
						{
							name: "Utilisations max",
							id: "max_uses",
						},
						{
							name: "Expiration",
							id: "expiration",
						},
						{
							name: "Association",
							id: "association",
							visible: user?.scope === EUserScope.Root,
						},
					]}
					baseUrl={url}
					line={(i: TInvitation) => [
						<Cell className={"flex"}>
							{ i.link !== undefined &&
								<div className={"flex items-center flex-wrap"}>
									<button
										type={"button"} className={"icon-control"} aria-label={"Afficher le QR code"} onClick={() => {
											setModalQrCode(true);
											setQrCode(sharing(i.link!));
											setQrLogo(undefined);
											setQrClub(i.association);
										}}
									><QRCodeScanner/>
									</button>
									<LinkCell link={sharing(i.link)}/>
									{ !target && smtp.status === 200 &&
										<button
											type={"button"} className={"icon-control"} aria-label={"Envoyer par e-mail"} onClick={() => {
												setModalMail(true);
												setInvitation(i.id);
											}}
										><Mail/>
										</button> }
								</div> }
						</Cell>,
						<Cell>
							{ i.status === "Enabled" &&
								<button
									type={"button"} className={"icon-control text-red"} aria-label={"Désactiver le lien"} onClick={() => {
										api(`/invitation/${i.id}/disable`, { method: "PATCH" }).then((res) => {
											if (res.status === 200) {
												toast("Invitation désactivée", { type: "success" });
												doReload();
											} else if (res.status === 404) {
												toast(res.message, { type: "warning" });
											} else {
												toast(res.message, { type: "error" });
											}
										});
									}}
								><LinkIcon/>
								</button> }
						</Cell>,
						<Cell>
							{ i.label }
						</Cell>,
						<Cell>
							{ EUserScopeToString(i.role) }
						</Cell>,
						<Cell>
							{ i.uses }
						</Cell>,
						<Cell>
							{ i.max_uses !== null ? i.max_uses : "Infini" }
						</Cell>,
						<Cell>
							{ i.expiration !== null ?
								`${dateToFrenchString(new Date(i.expiration))} ${timeToFrenchString(new Date(i.expiration), true)}` :
								"Jamais" }
						</Cell>,
						<>
							{ user?.scope === EUserScope.Root &&
								<Cell>
									<Link to={`/associations/${i.association.id}`}>
										{ i.association.name }
									</Link>
								</Cell> }
						</>,
					]}
					action={
						<Button onClick={() => navigate("/invitations/new")}>
							Créer une invitation
						</Button>
					}
				/>
			</Card>

			<Modal title={"QR-Code d'invitation"} visible={modalQrCode} setVisible={setModalQrCode} width={"w-auto"}>
				<div className={"flex flex-col items-center justify-center m-4 relative"} ref={canvasRef}>
					<p className="font-bold mb-3 break-words">{ qrClub?.name }</p>
					<div className={"bg-white p-4 rounded-xl"}>
						<QRCodeSVG
							bgColor={"#ffffff"}
							fgColor={qrColors?.ink ?? "#0a151c"}
							value={qrCode}
							level={"Q"}
							height={"min(54vw, 36dvh)"}
							width={"min(54vw, 36dvh)"}
							imageSettings={{
								src: logo,
								height: 25,
								width: 25,
								excavate: true,
							}}
						/>
					</div>
					<button
						type={"button"} className={"ui-button ride-primary flex gap-2 items-center text-sm font-semibold px-4 py-3 mt-4"} aria-label={"Télécharger le QR code"} onClick={() => {
							if (canvasRef.current) {
								const canva = canvasRef.current.querySelector("canvas");
								if (canva) {
									const img = canva.toDataURL("image/png").replace("image/png", "image/octet-stream");
									if (downLoadQrCode.current) {
										downLoadQrCode.current.download = "qrcode.png";
										downLoadQrCode.current.href = img;
										downLoadQrCode.current.click();
									}
								}
							}
						}}
					><Download className={"w-5 h-5"}/>Télécharger le QR code
					</button>
					<a className={"hidden"} target={"_blank"} ref={downLoadQrCode}/>
					<QRCodeCanvas
						style={{ display: "none" }}
						bgColor={"#ffffff"}
						fgColor={qrColors?.ink ?? "#0a151c"}
						value={qrCode}
						level={"Q"}
						size={500}
						includeMargin={true}
						imageSettings={{
							src: logo,
							height: 100,
							width: 100,
							excavate: true,
						}}
					/>
				</div>
			</Modal>

			<Modal title={"Envoyer un mail"} visible={modalMail} setVisible={setModalMail} width={"w-auto"}>
				<form className={"flex flex-col items-center gap-2 p-4"} onSubmit={e => e.preventDefault()}>
					<Input placeholder={"Email"} value={mail} onInput={e => setMail(e.currentTarget.value)}/>
					<Button
						onClick={() => {
							api(`/invitation/${invitation}/send-mail`, {
								method: "POST",
								body: { dest: mail },
							}).then((res) => {
								if (res.status === 200) {
									toast("Mail envoye avec succes", { type: "success" });
									setMail("");
									setModalMail(false);
								} else {
									toast(`Erreur: ${res.message}`, { type: "error" });
									doReload();
								}
							});
						}}
					>
						Envoyer le mail
					</Button>
				</form>
			</Modal>
		</>
	);
}

function LinkCell(props: { link: string }) {
	const input = useRef<HTMLInputElement>(null);
	const [copied, setCopied] = useState(false);

	return (
		<>
			{ copied ?
				<CheckCircle size={16} className={"cursor-pointer text-green"}/> :
				<button
					type={"button"} className={"icon-control"} aria-label={"Copier le lien"} onClick={() => {
						if (input.current) {
							input.current.select();
							input.current.setSelectionRange(0, 999999);
							navigator.clipboard.writeText(input.current.value).then(() => {
								toast("Lien copié", { type: "success" });
								setCopied(true);
								setTimeout(() => {
									setCopied(false);
								}, 1500);
							});
						}
					}}
				><ContentCopy/>
				</button> }
			<input className={"hidden"} value={props.link} ref={input}/>
		</>
	);
}

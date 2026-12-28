import {
	ChevronLeft, ChevronRight, Image as ImageIcon, Maximize, X, ZoomIn, ZoomOut,
} from "lucide-preact";
import type { ComponentChildren } from "preact";
import {
	useLayoutEffect, useRef, useState,
} from "preact/hooks";
import type {
	Article, GuidePin, GuideView,
} from "./model";
import { views } from "./views";
import "./walkthrough.css";

type Reference = {
	view: GuideView;
	pin: GuidePin
};
type Open = (view: GuideView, pin?: GuidePin) => void;

function AnnotatedImage({
	view, selected, zoom, open,
}: {
	view: GuideView;
	selected?: GuidePin;
	zoom?: boolean;
	open?: Open;
}) {
	const frame = useRef<HTMLDivElement>(null);
	const [failed, setFailed] = useState(false);
	const [size, setSize] = useState({
		width: 0,
		height: 0,
	});
	const [ratio, setRatio] = useState(0);
	useLayoutEffect(() => {
		const el = frame.current;
		if (!el) { return; }
		const observer = new ResizeObserver(([entry]) => setSize(entry.contentRect));
		observer.observe(el);
		return () => observer.disconnect();
	}, [failed]);
	const {
		width, height,
	} = size;
	const fit = ratio ? Math.min(width, height * ratio) : 0;
	// Keep the highlighted control and some context visible, including on small phones.
	const scale = zoom && selected && fit ?
		Math.max(1.1, Math.min(
			Math.max(1.5, (ratio > 1 ? 1650 : 800) / fit),
			Math.min(width - 76, width * 0.86) / (fit * selected[3] / 100),
			Math.min(height - 76, height * 0.82) / (fit / ratio * selected[4] / 100),
		)) : 1;
	const displayWidth = fit * scale;
	useLayoutEffect(() => {
		const el = frame.current;
		if (!el || !selected || !displayWidth) { return; }
		const [
			, x,
			y,
			w,
			h,
		] = selected;
		el.scrollLeft = displayWidth * (x + w / 2) / 100 - width / 2;
		el.scrollTop = displayWidth / ratio * (y + h / 2) / 100 - height / 2;
	}, [
		selected,
		displayWidth,
		width,
		height,
		ratio,
	]);

	if (failed) {
		return <p className="guide-missing" role="status">L’image est indisponible. Suivez les indications écrites.</p>;
	}
	const pins = selected ? [selected] : view.pins;
	// The frame's padding is also available for labels near the edge.
	const sides = markerSides(pins, displayWidth || 260, displayWidth / ratio || 490, frame.current?.clientWidth ?? width, frame.current?.clientHeight ?? height);
	return (
		<div className="guide-frame" ref={frame} data-zoom={!!zoom} data-landscape={ratio > 1}>
			<div className="guide-photo" style={{ width: displayWidth || "100%" }}>
				<img
					src={`/assets/guide/${view.image}.webp`} alt={view.title}
					onLoad={event => setRatio(event.currentTarget.naturalWidth / event.currentTarget.naturalHeight)}
					onError={() => setFailed(true)}
				/>
				{ open && <button type="button" aria-label={`Agrandir l’image · ${view.title}`} onClick={() => open(view)}/> }
				{ pins.map((pin, index) => {
					const [
						step,
						x,
						y,
						w,
						h,
					] = pin;
					const side = sides[index];
					return (
						<span
							key={index} aria-hidden="true" className={`guide-spot guide-spot-${side}`}
							onClick={open && (() => open(view, pin))}
							style={{
								left: `${x}%`,
								top: `${y}%`,
								width: `${w}%`,
								height: `${h}%`,
							}}
						>
							<span>{ step }</span>
						</span>
					);
				}) }
			</div>
		</div>
	);
}

// Place the number outside the control, on the side with room for it.
// A neighbouring control should not end up underneath the label.
function markerSides(pins: GuidePin[], w: number, h: number, frameWidth: number, frameHeight: number) {
	const dx = Math.max(0, (frameWidth - w) / 2);
	const dy = Math.max(0, (frameHeight - h) / 2);
	const boxes = pins.map(pin => ({
		x: pin[1] * w / 100,
		y: pin[2] * h / 100,
		width: pin[3] * w / 100,
		height: pin[4] * h / 100,
	}));
	const used: {
		x: number;
		y: number
	}[] = [];
	return boxes.map((box) => {
		const cx = box.x + box.width / 2;
		const cy = box.y + box.height / 2;
		const choices = [
			{
				side: "left",
				x: box.x - 17,
				y: cy,
			},
			{
				side: "right",
				x: box.x + box.width + 17,
				y: cy,
			},
			{
				side: "top",
				x: cx,
				y: box.y - 17,
			},
			{
				side: "bottom",
				x: cx,
				y: box.y + box.height + 17,
			},
		];
		const fits = choices.filter(({
			x, y,
		}) =>
			x >= 16 - dx && x <= w + dx - 16 && y >= 16 - dy && y <= h + dy - 16 &&
			used.every(other => Math.hypot(x - other.x, y - other.y) > 31));
		const choice = fits.find(({
			x, y,
		}) => boxes.every(other =>
			other === box || x + 17 <= other.x || x - 17 >= other.x + other.width ||
			y + 17 <= other.y || y - 17 >= other.y + other.height)) ?? fits[0] ?? choices[cy > h / 2 ? 2 : 3];
		used.push(choice);
		return choice.side;
	});
}

function Example({
	view, open,
}: {
	view: GuideView;
	open: Open
}) {
	return (
		<figure className="guide-example">
			<div className="guide-example-head">
				<strong>{ view.title }</strong>
				<button type="button" onClick={() => open(view)}><Maximize size={16}/>Agrandir</button>
			</div>
			<AnnotatedImage view={view} open={open}/>
			<figcaption>
				{ view.pins.map((pin, index) =>
					<button type="button" key={index} onClick={() => open(view, pin)}>
						<span className="guide-number"><span className="sr-only">Étape </span>{ pin[0] }</span>
						<span>{ pin[5] }</span>
						<ZoomIn size={18} aria-label="Voir le détail"/>
					</button>) }
			</figcaption>
		</figure>
	);
}

function Pager({
	current, count, label, onChange,
}: {
	current: number;
	count: number;
	label: string;
	onChange: (i: number) => void;
}) {
	if (count < 2) { return null; }
	return (
		<div className="guide-pager">
			<button type="button" disabled={current === 0} onClick={() => onChange(current - 1)} aria-label="Précédent">
				<ChevronLeft size={21}/>
			</button>
			<span aria-live="polite">{ label } { current + 1 } sur { count }</span>
			<button type="button" disabled={current + 1 === count} onClick={() => onChange(current + 1)} aria-label="Suivant">
				<ChevronRight size={21}/>
			</button>
		</div>
	);
}

function CloseUp({
	references, start, detail, onDismiss,
}: {
	references: Reference[];
	start: number;
	detail: boolean;
	onDismiss: () => void;
}) {
	const dialog = useRef<HTMLDialogElement>(null);
	const [index, setIndex] = useState(start);
	const [zoom, setZoom] = useState(detail);
	const {
		view, pin,
	} = references[index];
	useLayoutEffect(() => {
		const el = dialog.current!;
		el.showModal();
		return () => el.close();
	}, []);
	return (
		<dialog className="guide-closeup" ref={dialog} onClose={onDismiss} aria-labelledby="visual-title">
			<div className="guide-example-head">
				<strong id="visual-title">{ view.title }</strong>
				<button type="button" onClick={() => dialog.current?.close()}><X size={20}/>Fermer</button>
			</div>
			<AnnotatedImage key={view.image} view={view} selected={pin} zoom={zoom}/>
			<p aria-live="polite"><strong>Étape { pin[0] }</strong> { pin[5] }</p>
			<div className="guide-controls">
				<Pager label="Repère" current={index} count={references.length} onChange={setIndex}/>
				<button type="button" onClick={() => setZoom(!zoom)}>
					{ zoom ? <><ZoomOut size={18}/>Vue entière</> : <><ZoomIn size={18}/>Voir le détail</> }
				</button>
			</div>
		</dialog>
	);
}

export function Walkthrough({
	item, steps, children,
}: {
	item: Article;
	steps: ComponentChildren[];
	children: ComponentChildren;
}) {
	const images = views[item.id] ?? [];
	const references = images.flatMap(view => view.pins.map(pin => ({
		view,
		pin,
	})));
	const [current, setCurrent] = useState(0);
	const [focus, setFocus] = useState<{
		start: number;
		detail: boolean
	}>();
	const open: Open = (view, pin) => {
		setCurrent(images.indexOf(view));
		setFocus({
			start: references.findIndex(ref => ref.view === view && (!pin || pin === ref.pin)),
			detail: !!pin,
		});
	};
	const wide = item.platform === "web" || item.id.startsWith("moto-auto");
	return (
		<section className={`guide-walk${wide ? " guide-wide" : ""}`} aria-label="Étapes illustrées">
			<div>
				<ol>
					{ steps.map((text, i) => {
						const refs = references.filter(ref => ref.pin[0] === i + 1);
						return (
							<li key={i} data-illustrated={!!refs.length}>
								<div className="guide-instruction">
									{ text }
									{ refs.length > 0 &&
										<button type="button" className="guide-look" onClick={() => open(refs[0].view, refs[0].pin)}>
											<ImageIcon size={17}/>Voir l’étape { i + 1 } en image{ refs.length > 1 && "s" }
										</button> }
								</div>
								{ refs.filter(({
									pin, view,
								}) => view.pins[0] === pin).map(({ view }) =>
									<Example key={view.image} view={view} open={open}/>) }
							</li>
						);
					}) }
				</ol>
				{ children }
			</div>
			{ images.length > 0 &&
				<div className="guide-gallery" aria-label="Captures d’écran">
					<Pager label="Image" current={current} count={images.length} onChange={setCurrent}/>
					<Example key={images[current].image} view={images[current]} open={open}/>
				</div> }
			{ focus && <CloseUp references={references} start={focus.start} detail={focus.detail} onDismiss={() => setFocus(undefined)}/> }
		</section>
	);
}

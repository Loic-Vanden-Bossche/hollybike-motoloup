import {
	useEffect,
	useRef, useState,

} from "preact/hooks";
import { clsx } from "clsx";
import {
	EChartsCoreOption,
	EChartsType,
	init,
	use,
} from "echarts/core";
import { BarChart } from "echarts/charts";
import { PieChart } from "echarts/charts";
import {
	GridComponent,
	LegendComponent,
	TitleComponent,
	TooltipComponent,
} from "echarts/components";
import { CanvasRenderer } from "echarts/renderers";

use([
	BarChart,
	PieChart,
	TooltipComponent,
	GridComponent,
	LegendComponent,
	TitleComponent,
	CanvasRenderer,
]);

interface EChartProps {
	option: EChartsCoreOption,
	height?: number,
	className?: string
}

export function EChart({
	option,
	height = 320,
	className,
}: EChartProps) {
	const containerRef = useRef<HTMLDivElement>(null);
	const chartRef = useRef<EChartsType | null>(null);
	const [motion] = useState(() => window.matchMedia("(prefers-reduced-motion: reduce)"));
	const [reduced, setReduced] = useState(motion.matches);

	useEffect(() => {
		const onMotionChange = () => setReduced(motion.matches);
		motion.addEventListener("change", onMotionChange);
		return () => motion.removeEventListener("change", onMotionChange);
	}, [motion]);

	useEffect(() => {
		if (containerRef.current === null) {
			return;
		}

		const chart = init(containerRef.current);
		chartRef.current = chart;

		const observer = new ResizeObserver(([entry]) => {
			if (entry.target.clientWidth !== chart.getWidth() || entry.target.clientHeight !== chart.getHeight()) {
				chart.resize();
			}
		});
		observer.observe(containerRef.current);

		return () => {
			observer.disconnect();
			chart.dispose();
			chartRef.current = null;
		};
	}, []);

	useEffect(() => {
		if (chartRef.current === null) {
			return;
		}

		chartRef.current.setOption({
			animation: !reduced,
			animationDuration: 420,
			animationDurationUpdate: 220,
			animationEasing: "cubicOut",
			animationEasingUpdate: "cubicInOut",
			animationThreshold: 2_000,
			progressiveThreshold: 3_000,
			progressive: 400,
			hoverLayerThreshold: 3_000,
			useUTC: false,
			...option,
		} as any);
	}, [option, reduced]);

	return (
		<div
			ref={containerRef}
			className={clsx("w-full", className)}
			style={{ height: `${height}px` }}
		/>
	);
}

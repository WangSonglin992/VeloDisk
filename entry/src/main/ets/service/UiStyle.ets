import { accentBgColor, accentColor } from './Theme';
import { isPcDevice, isTabletDevice } from './Responsive';

export const STYLE_CLASSIC: string = 'classic';
export const STYLE_CRYSTAL: string = 'crystal';
export const STYLE_NOCTURNE: string = 'nocturne';

export function normalizeUiStyle(value: string): string {
  if (value === STYLE_CRYSTAL || value === STYLE_NOCTURNE) {
    return value;
  }
  return STYLE_CLASSIC;
}

export function isCrystal(style: string): boolean {
  return style === STYLE_CRYSTAL;
}

export function isNocturne(style: string): boolean {
  return style === STYLE_NOCTURNE;
}

export function stylePageBg(style: string): ResourceColor {
  if (isCrystal(style)) {
    return $r('app.color.crystal_page_bg');
  }
  if (isNocturne(style)) {
    return $r('app.color.nocturne_page_bg');
  }
  return $r('app.color.page_bg');
}

export function stylePageBg2(style: string): ResourceColor {
  if (isCrystal(style)) {
    return $r('app.color.crystal_page_bg_2');
  }
  if (isNocturne(style)) {
    return $r('app.color.nocturne_page_bg_2');
  }
  return $r('app.color.page_bg');
}

export function stylePageGradient(style: string): LinearGradientOptions {
  const first = stylePageBg(style);
  const second = stylePageBg2(style);
  return {
    angle: 150,
    colors: [[first, 0.0], [second, 0.55], [first, 1.0]]
  };
}

export function styleSidebarBg(style: string): ResourceColor {
  if (isCrystal(style)) {
    return $r('app.color.crystal_sidebar_bg');
  }
  if (isNocturne(style)) {
    return $r('app.color.nocturne_sidebar_bg');
  }
  return $r('app.color.sidebar_bg');
}

export function styleCardBg(style: string): ResourceColor {
  if (isCrystal(style)) {
    return $r('app.color.crystal_card_bg');
  }
  if (isNocturne(style)) {
    return $r('app.color.nocturne_card_bg');
  }
  return $r('app.color.card_bg');
}

export function styleCardBorder(style: string): ResourceColor {
  if (isCrystal(style)) {
    return $r('app.color.crystal_card_border');
  }
  if (isNocturne(style)) {
    return $r('app.color.nocturne_card_border');
  }
  return $r('app.color.divider');
}

export function styleCardBorderWidth(style: string): number {
  return isCrystal(style) || isNocturne(style) ? 1 : 0;
}

export function styleInsetBg(style: string): ResourceColor {
  if (isCrystal(style)) {
    return $r('app.color.crystal_inset_bg');
  }
  if (isNocturne(style)) {
    return $r('app.color.nocturne_inset_bg');
  }
  return $r('app.color.page_bg');
}

export function styleChipBg(style: string): ResourceColor {
  if (isCrystal(style)) {
    return $r('app.color.crystal_chip_bg');
  }
  if (isNocturne(style)) {
    return $r('app.color.nocturne_chip_bg');
  }
  return $r('app.color.chip_bg');
}

export function styleWarnBg(style: string): ResourceColor {
  if (isNocturne(style)) {
    return $r('app.color.nocturne_warn_bg');
  }
  if (isCrystal(style)) {
    return $r('app.color.warn_bg');
  }
  return $r('app.color.warn_bg');
}

export function styleWarnBorder(style: string): ResourceColor {
  if (isNocturne(style)) {
    return $r('app.color.nocturne_warn_border');
  }
  return '#00000000';
}

export function styleAccent(style: string, accentName: string): ResourceColor {
  if (isCrystal(style)) {
    return $r('app.color.crystal_accent');
  }
  if (isNocturne(style)) {
    return $r('app.color.nocturne_accent');
  }
  return accentColor(accentName);
}

export function styleAccentBg(style: string, accentName: string): ResourceColor {
  if (isCrystal(style)) {
    return $r('app.color.crystal_accent_bg');
  }
  if (isNocturne(style)) {
    return $r('app.color.nocturne_accent_bg');
  }
  return accentBgColor(accentName);
}

export function styleAccentAlt(style: string): ResourceColor {
  if (isCrystal(style)) {
    return $r('app.color.crystal_accent_2');
  }
  if (isNocturne(style)) {
    return $r('app.color.nocturne_accent_alt');
  }
  return $r('app.color.accent');
}

/**
 * CrystalDiskMark-style result bars use two distinct data colours: the style
 * accent for reads and a second colour for writes (green in Classic, teal in
 * Crystal, cyan in Nocturne). These are data colours, not status colours.
 */
export function styleBenchmarkWrite(style: string): ResourceColor {
  if (isCrystal(style)) {
    return $r('app.color.crystal_accent_2');
  }
  if (isNocturne(style)) {
    return $r('app.color.nocturne_accent_alt');
  }
  return $r('app.color.good');
}

export function styleOnAccent(style: string): ResourceColor {
  if (isNocturne(style)) {
    return $r('app.color.nocturne_on_accent');
  }
  if (isCrystal(style)) {
    return $r('app.color.crystal_on_accent');
  }
  return Color.White;
}

export function styleCardRadius(style: string): number {
  if (isCrystal(style)) {
    return 22;
  }
  if (isNocturne(style)) {
    return 8;
  }
  return 16;
}

export function styleControlRadius(style: string,
  pc: boolean = isPcDevice() || isTabletDevice()): number {
  if (isCrystal(style)) {
    return pc ? 16 : 22;
  }
  if (isNocturne(style)) {
    return 6;
  }
  return pc ? 8 : 20;
}

export function styleNavRadius(style: string): number {
  if (isCrystal(style)) {
    return 14;
  }
  if (isNocturne(style)) {
    return 6;
  }
  return 8;
}

export function styleChipRadius(style: string): number {
  if (isCrystal(style)) {
    return 18;
  }
  if (isNocturne(style)) {
    return 6;
  }
  return 14;
}

export function styleBlur(style: string): number {
  return isCrystal(style) ? 18 : 0;
}

export function styleShadow(style: string): ShadowOptions {
  if (isCrystal(style)) {
    return {
      radius: 18,
      color: $r('app.color.crystal_shadow'),
      offsetX: 0,
      offsetY: 6
    } as ShadowOptions;
  }
  return {
    radius: 0,
    color: '#00000000',
    offsetX: 0,
    offsetY: 0
  } as ShadowOptions;
}

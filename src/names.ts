import type { ChamberType } from './world';

export function chamberName(t: ChamberType): string {
  return (
    {
      queen: 'Царская камера',
      nursery: 'Ясли',
      storage: 'Кладовая',
      fungus: 'Грибная',
      barracks: 'Казарма',
      graveyard: 'Усыпальница',
      vent: 'Вентиляционная шахта',
    } as Record<ChamberType, string>
  )[t];
}

export function chamberIcon(t: ChamberType): string {
  return (
    {
      queen: '👑',
      nursery: '🥚',
      storage: '🌰',
      fungus: '🍄',
      barracks: '⚔',
      graveyard: '🪦',
      vent: '💨',
    } as Record<ChamberType, string>
  )[t];
}

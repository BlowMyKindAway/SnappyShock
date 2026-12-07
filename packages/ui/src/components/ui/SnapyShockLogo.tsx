import React from 'react';
import snapyshockLogo from '@/assets/snapyshock-logo.png';
import { useI18n } from '@/lib/i18n';

interface SnapyShockLogoProps {
  className?: string;
  width?: number;
  height?: number;
  isAnimated?: boolean;
  variant?: 'default' | 'splash';
}

export const SnapyShockLogo: React.FC<SnapyShockLogoProps> = ({
  className = '',
  width = 70,
  height = 70,
  isAnimated = false,
}) => {
  const { t } = useI18n();

  return (
    <img
      src={snapyshockLogo}
      alt={t('common.openChamberLogoAlt')}
      width={width}
      height={height}
      style={{ width, height }}
      className={`object-contain select-none ${isAnimated ? 'animate-pulse' : ''} ${className}`.trim()}
    />
  );
};

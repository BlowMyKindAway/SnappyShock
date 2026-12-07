import React from 'react';
import snapyshockLogo from '@/assets/snapyshock-logo.png';

interface AboutLogoProps {
  size?: number;
  className?: string;
}

export const AboutLogo: React.FC<AboutLogoProps> = ({ size = 48, className = '' }) => (
  <img
    src={snapyshockLogo}
    alt="SnapyShock"
    width={size}
    height={size}
    style={{ width: size, height: size }}
    className={`rounded-xl object-contain select-none ${className}`.trim()}
  />
);

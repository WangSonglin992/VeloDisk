export class AppSettings {
  useCelsius: boolean = true;
  alarmTemperature: number = 55;
  threshold05: number = 1;
  thresholdC5: number = 1;
  thresholdC6: number = 1;
  thresholdFF: number = 10;
  rawHexadecimal: boolean = false;
  hideSerial: boolean = false;
  language: string = 'auto';
  themeMode: string = 'auto';
  accentColor: string = 'velo';
  uiStyle: string = 'classic';

  duplicate(): AppSettings {
    const next: AppSettings = new AppSettings();
    next.useCelsius = this.useCelsius;
    next.alarmTemperature = this.alarmTemperature;
    next.threshold05 = this.threshold05;
    next.thresholdC5 = this.thresholdC5;
    next.thresholdC6 = this.thresholdC6;
    next.thresholdFF = this.thresholdFF;
    next.rawHexadecimal = this.rawHexadecimal;
    next.hideSerial = this.hideSerial;
    next.language = this.language;
    next.themeMode = this.themeMode;
    next.accentColor = this.accentColor;
    next.uiStyle = this.uiStyle;
    return next;
  }
}

import preferences from '@ohos.data.preferences';
import common from '@ohos.app.ability.common';

export class ConfigManager {
  private static readonly PREF_NAME = 'MyPetSettings';
  private static readonly KEY_CITY_CODE = 'weather_city_code';
  private static readonly KEY_CITY_NAME = 'weather_city_name';

  static async saveCity(context: common.Context, adcode: string, cityName: string) {
    let pref = await preferences.getPreferences(context, this.PREF_NAME);
    await pref.put(this.KEY_CITY_CODE, adcode);
    await pref.put(this.KEY_CITY_NAME, cityName);
    await pref.flush();
  }
  static async getCityCode(context: common.Context): Promise<string> {
    let pref = await preferences.getPreferences(context, this.PREF_NAME);
    return (await pref.get(this.KEY_CITY_CODE, '440200')) as string;
  }
  static async getCityName(context: common.Context): Promise<string> {
    let pref = await preferences.getPreferences(context, this.PREF_NAME);
    return (await pref.get(this.KEY_CITY_NAME, '韶关')) as string;
  }
}
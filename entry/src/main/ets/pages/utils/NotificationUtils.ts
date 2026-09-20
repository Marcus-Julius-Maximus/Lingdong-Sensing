import notificationManager from '@ohos.notificationManager';
import wantAgent, { WantAgent } from '@ohos.app.ability.wantAgent';
import hilog from '@ohos.hilog';

export class NotificationUtils {
  private static lastAlarmTime: number = 0;
  private static lastFenceAlarmTime: number = 0;
  private static isAlreadyOverspeed: boolean = false;
  private static readonly BUNDLE_NAME = 'cnm.example.petwearablenb';

  static checkTemperature(temp: number) {
    hilog.info(0x0000, 'Notification', `Checking temp: ${temp}`);
    if (temp >= 39.1) {
      let now = new Date().getTime();
      if (now - this.lastAlarmTime > 30000) {
        this.publishTemperatureAlarm(temp);
        this.lastAlarmTime = now;
      }
    }
  }
  static checkFenceStatus(isInside: boolean) {
    hilog.info(0x0000, 'Notification', `Checking fence status: ${isInside}`);

    if (isInside === false) {
      let now = new Date().getTime();
      if (now - this.lastFenceAlarmTime > 30000) {
        this.publishFenceAlarm();
        this.lastFenceAlarmTime = now;
        this.isAlreadyOverspeed = true;
      }
    }else {
      if (this.isAlreadyOverspeed === true) {
        this.publishFenceBackAlarm();
        this.isAlreadyOverspeed = false;
      }
      hilog.info(0x0000, 'Notification', '宠物在围栏内，安全。');
    }
  }

  static async publishFenceBackAlarm() {
    try {
      const agent = await this.createWantAgent();

      let notificationRequest: notificationManager.NotificationRequest = {
        id: 1003,
        notificationSlotType: notificationManager.SlotType.SOCIAL_COMMUNICATION,

        content: {
          notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
          normal: {
            title: '宠物已回到安全区域',
            text: `监测到宠物已重新进入围栏范围。`,
            additionalText: '警报解除'
          }
        },
        wantAgent: agent,
        tapDismissed: true,
        deliveryTime: new Date().getTime(),
        isFloatingIcon: true
      };

      await notificationManager.publish(notificationRequest);
      hilog.info(0x0000, 'Notification', 'Success: Back to fence notification published.');
    } catch (err) {
      hilog.error(0x0000, 'Notification', `Back Alarm Error: ${err.code}`);
    }
  }
  static async publishFenceAlarm() {
    try {
      const agent = await this.createWantAgent();

      let notificationRequest: notificationManager.NotificationRequest = {
        id: 1002,
        notificationSlotType: notificationManager.SlotType.SOCIAL_COMMUNICATION,

        content: {
          notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
          normal: {
            title: '宠物越界告警',
            text: `监测到宠物已离开安全围栏区域！`,
            additionalText: '请立即确认宠物位置'
          }
        },
        wantAgent: agent,
        tapDismissed: true,
        deliveryTime: new Date().getTime(),
        isFloatingIcon: true
      };

      await notificationManager.publish(notificationRequest);
      hilog.info(0x0000, 'Notification', 'Success: Fence notification published.');
    } catch (err) {
      hilog.error(0x0000, 'Notification', `Fence Publish Error: ${err.code}`);
    }
  }
  static async publishTemperatureAlarm(temp: number) {
    try {

      const agent = await this.createWantAgent();
      let notificationRequest: notificationManager.NotificationRequest = {
        id: 1001,
        notificationSlotType: notificationManager.SlotType.SOCIAL_COMMUNICATION,
        content: {
          notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
          normal: {
            title: '🔥 宠物温控紧急告警',
            text: `监测到宠物当前体温为 ${temp}℃`,
            additionalText: '请立即检查宠物及环境'
          }
        },
        wantAgent: agent,
        tapDismissed: true,
        deliveryTime: new Date().getTime(),
        isFloatingIcon: true
      };
      await notificationManager.publish(notificationRequest);
      hilog.info(0x0000, 'Notification', 'Success: Notification published.');
    } catch (err) {
      hilog.error(0x0000, 'Notification', `Publish Error: ${err.code} ${err.message}`);
      if (err.code === 16000151) {
        hilog.warn(0x0000, 'Notification', 'Slot missing, attempting emergency bypass...');
        this.emergencyPublish(temp);
      }
    }
  }

  private static emergencyPublish(temp: number) {
    notificationManager.publish({
      id: 2002,
      content: {
        notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
        normal: {
          title: '紧急告警',
          text: `温度超标：${temp}℃`
        }
      }
    }).catch((e: Error) => {
      hilog.error(0x0000, 'Notification', 'Emergency publish failed too');
    });
  }

  static async requestPermission() {
    try {
      await notificationManager.requestEnableNotification();
      await notificationManager.addSlot(notificationManager.SlotType.SOCIAL_COMMUNICATION);
      hilog.info(0x0000, 'Notification', 'Permission and Slot initialized.');
    } catch (err) {
      hilog.error(0x0000, 'Notification', `Request Permission Error: ${JSON.stringify(err)}`);
    }
  }

  private static async createWantAgent(): Promise<WantAgent> {
    let wantAgentInfo: wantAgent.WantAgentInfo = {
      wants: [
        {
          bundleName: this.BUNDLE_NAME,
          abilityName: 'EntryAbility',
        }
      ],
      operationType: wantAgent.OperationType.START_ABILITY,
      requestCode: 0,
      wantAgentFlags: [wantAgent.WantAgentFlags.CONSTANT_FLAG]
    };
    return await wantAgent.getWantAgent(wantAgentInfo);
  }
}
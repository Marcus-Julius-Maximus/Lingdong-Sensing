import { picker } from '@kit.CoreFileKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { preferences } from '@kit.ArkData';
import { router, promptAction } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { http } from '@kit.NetworkKit';
import { util } from '@kit.ArkTS';

// 👇 新增：定义更新接口返回的数据格式
interface UpdateResponse {
  code: number;
  msg: string;
}
// 👆 新增结束

@Entry
@Component
struct UserPage {
  @StorageLink('userName') userName: string = '';
  @StorageLink('userBio') userBio: string = '';
  @StorageLink('userIcon') userIcon: string = '';

  @State isSaving: boolean = false;
  private serverUrl: string = '';

  async saveSettings() {
    this.isSaving = true;
    try {
      let pref = await preferences.getPreferences(getContext(this), 'user_store');
      let token = await pref.get('token', '') as string;

      if (!token) {
        promptAction.showToast({ message: '登录已失效，请重新登录' });
        return;
      }

      let base64Str = '';

      // 如果头像是本地文件（刚选的），我们就把它转成 Base64 上传
      if (this.userIcon && this.userIcon.startsWith('file://')) {
        let realPath = this.userIcon.replace('file://', '').split('?')[0];
        try {
          let file = await fs.open(realPath, fs.OpenMode.READ_ONLY);
          let stat = await fs.stat(file.fd);
          let buffer = new ArrayBuffer(stat.size);
          await fs.read(file.fd, buffer);
          await fs.close(file);

          let base64Helper = new util.Base64Helper();
          base64Str = base64Helper.encodeToStringSync(new Uint8Array(buffer));
        } catch(err) {
          console.error("图片转码失败:", err);
        }
      }

      let httpRequest = http.createHttp();
      let response = await httpRequest.request(
        this.serverUrl + 'update_profile.php',
        {
          method: http.RequestMethod.POST,
          header: { 'Content-Type': 'application/json' },
          extraData: {
            "token": token,
            "nickname": this.userName,
            "bio": this.userBio,
            "avatar_base64": base64Str
          },
          expectDataType: http.HttpDataType.OBJECT
        }
      );

      // 👇 修复：使用明确的接口类型，去掉 any
      let resData = response.result as UpdateResponse;

      if (resData.code === 200) {
        promptAction.showToast({ message: '云端同步成功' });
        await pref.put('name', this.userName);
        await pref.put('bio', this.userBio);
        await pref.flush();
        router.back();
      } else {
        promptAction.showToast({ message: resData.msg || '保存失败' });
      }
      httpRequest.destroy();
    } catch (err) {
      console.error('保存失败', err);
      promptAction.showToast({ message: '网络错误，无法连接服务器' });
    } finally {
      this.isSaving = false;
    }
  }

  async selectImage() {
    try {
      let photoPicker = new picker.PhotoViewPicker();
      let photoSelectOptions = new picker.PhotoSelectOptions();
      photoSelectOptions.MIMEType = picker.PhotoViewMIMETypes.IMAGE_TYPE;
      photoSelectOptions.maxSelectNumber = 1;

      let result = await photoPicker.select(photoSelectOptions);

      if (result && result.photoUris && result.photoUris.length > 0) {
        let srcUri = result.photoUris[0];
        let context = getContext(this);
        let destPath = context.filesDir + '/usericon.png';

        let file = await fs.open(srcUri, fs.OpenMode.READ_ONLY);
        let destFile = await fs.open(destPath, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);

        await fs.copyFile(file.fd, destFile.fd);
        await fs.close(file);
        await fs.close(destFile);

        this.userIcon = 'file://' + destPath + '?t=' + new Date().getTime();
      }
    } catch (err) {
      let error = err as BusinessError;
      console.error(`[UserPage] 图片选择失败: ${error.code}, ${error.message}`);
    }
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      Column().width('100%').height('100%').backgroundColor('#F2F2F7')
      Scroll() {
        Column() {
          Row() {
            Button({ type: ButtonType.Circle }) { Image($r('app.media.previous')).width(20).height(20) }
            .width(40).height(40).backgroundColor('#FFFFFF').shadow({ radius: 10, color: '#10000000', offsetY: 4 })
            .onClick(() => router.back())

            Text('编辑个人资料').fontSize(18).fontWeight(FontWeight.Bold).fontColor('#1A1A1A')

            Text(this.isSaving ? '保存中...' : '保存')
              .fontSize(16).fontWeight(FontWeight.Medium).fontColor('#007DFF').backgroundColor('#E6F2FF')
              .padding({ left: 15, right: 15, top: 8, bottom: 8 }).borderRadius(15)
              .onClick(() => {
                if(!this.isSaving) this.saveSettings();
              })
          }
          .width('100%').justifyContent(FlexAlign.SpaceBetween).padding({ left: 20, right: 20, top: 60, bottom: 20 })

          Column() {
            Stack({ alignContent: Alignment.Bottom }) {
              Image(this.userIcon || $rawfile('Marcus.png'))
                .width(110).height(110).borderRadius(55).border({ width: 4, color: Color.White })
                .objectFit(ImageFit.Cover).shadow({ radius: 20, color: '#20000000', offsetY: 10 })
            }.onClick(() => this.selectImage()).margin({ top: 20, bottom: 10 })

            Text('点击更换头像').fontSize(13).fontColor('#999999').margin({ bottom: 30 })
          }

          Column({ space: 0 }) {
            Column() {
              Text('用户名').fontSize(14).fontColor('#666666').margin({ bottom: 8, left: 4 })
              TextInput({ text: this.userName, placeholder: '名字' })
                .placeholderColor('#CCCCCC').fontSize(16).onChange(v => this.userName = v)
                .height(55).backgroundColor('#F9F9F9').borderRadius(12).padding({ left: 15 })
            }.alignItems(HorizontalAlign.Start).width('100%').margin({ bottom: 25 })

            Column() {
              Text('个人简介').fontSize(14).fontColor('#666666').margin({ bottom: 8, left: 4 })
              TextArea({ text: this.userBio, placeholder: '介绍' })
                .placeholderColor('#CCCCCC').fontSize(16).onChange(v => this.userBio = v)
                .height(150).backgroundColor('#F9F9F9').borderRadius(12).padding({ left: 15, top: 15 })
            }.alignItems(HorizontalAlign.Start).width('100%')
          }.padding(25).width('92%').backgroundColor(Color.White).borderRadius(24).shadow({ radius: 15, color: '#08000000', offsetY: 8 })
        }.width('100%')
      }.scrollBar(BarState.Off)
    }.width('100%').height('100%')
  }
}
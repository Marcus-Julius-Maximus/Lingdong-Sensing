import { router, promptAction } from '@kit.ArkUI';
import { http } from '@kit.NetworkKit';
import { preferences } from '@kit.ArkData';

interface AuthData {
  token?: string;
  nickname?: string;
  avatar_url?: string;
  username?: string;
}

interface AuthResponse {
  code: number;
  msg: string;
  data?: AuthData | null;
}

@Entry
@Component
struct LoginPage {
  // --- 状态变量 ---
  @State isRegister: boolean = false;
  @State username: string = ''; // 既可以存用户名，也可以存邮箱
  @State password: string = '';
  @State verifyCode: string = ''; // 新增：验证码状态
  @State countdown: number = 0;   // 新增：验证码倒计时
  @State isLoading: boolean = false;

  // 你的服务器真实 IP
  private serverUrl: string = '';

  // --- 发送验证码逻辑 ---
  async sendVerifyCode() {
    if (!this.username) {
      promptAction.showToast({ message: '请先输入账号或邮箱' });
      return;
    }

    // 开启 60 秒倒计时
    this.countdown = 60;
    let timer = setInterval(() => {
      if (this.countdown > 0) {
        this.countdown--;
      } else {
        clearInterval(timer);
      }
    }, 1000);

    let httpRequest = http.createHttp();
    try {
      // 请求发送验证码接口 (需要你在 PHP 端新增这个接口)
      let response = await httpRequest.request(
        this.serverUrl + 'send_code.php',
        {
          method: http.RequestMethod.POST,
          header: { 'Content-Type': 'application/json' },
          extraData: { "account": this.username },
          expectDataType: http.HttpDataType.OBJECT
        }
      );

      let resData = response.result as AuthResponse;
      if (resData.code !== 200) {
        promptAction.showToast({ message: resData.msg || '发送失败' });
        this.countdown = 0; // 发送失败，重置倒计时
        clearInterval(timer);
      } else {
        promptAction.showToast({ message: '验证码已发送，请查收' });
      }
    } catch (err) {
      console.error(`[Code Error] ${JSON.stringify(err)}`);
      promptAction.showToast({ message: '网络错误，发送失败' });
      this.countdown = 0;
      clearInterval(timer);
    } finally {
      httpRequest.destroy();
    }
  }

  // --- 核心认证逻辑 ---
  async handleAuth() {
    // 增加验证码校验
    if (!this.username || !this.password || !this.verifyCode) {
      promptAction.showToast({ message: '账号、密码和验证码不能为空', bottom: 80 });
      return;
    }

    this.isLoading = true;
    let httpRequest = http.createHttp();
    let targetApi = this.isRegister ? 'register.php' : 'login.php';

    try {
      let response = await httpRequest.request(
        this.serverUrl + targetApi,
        {
          method: http.RequestMethod.POST,
          header: { 'Content-Type': 'application/json' },
          extraData: {
            "account": this.username,  // 统一传 account，由后端判断是邮箱还是用户名
            "password": this.password,
            "code": this.verifyCode    // 传验证码给后端校验
          },
          expectDataType: http.HttpDataType.OBJECT
        }
      );

      let resData = response.result as AuthResponse;

      if (resData.code === 200) {
        if (this.isRegister) {
          promptAction.showToast({ message: '注册成功，请直接登录' });
          this.isRegister = false;
        } else {
          promptAction.showToast({ message: '登录成功' });
          let pref = await preferences.getPreferences(getContext(this), 'user_store');

          await pref.put('token', resData.data?.token || '');
          if (resData.data?.nickname) {
            await pref.put('name', resData.data?.nickname);
          }
          await pref.flush();

          router.replaceUrl({ url: 'pages/Index' });
        }
      } else {
        promptAction.showToast({ message: resData.msg || '请求失败' });
      }

    } catch (err) {
      console.error(`[Auth Error] ${JSON.stringify(err)}`);
      promptAction.showToast({ message: '网络错误请检查' });
    } finally {
      this.isLoading = false;
      httpRequest.destroy();
    }
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      // --- 背景光影点缀 (保持原样) ---
      Circle().width(350).height(350).fill('#F0F5FF').position({ x: '30%', y: '-10%' }).blur(80)
      Circle().width(250).height(250).fill('#F5EFFF').position({ x: '-20%', y: '15%' }).blur(80)

      Column() {
        // --- 顶部标题区 (保持原样) ---
        Column() {
          Text(this.isRegister ? '创建账户' : '欢迎回来')
            .fontSize(32)
            .fontWeight(800)
            .fontFamily('sans-serif')
            .fontColor('#1D1D1F')
            .margin({ bottom: 10 })
            .letterSpacing(0.5)

          Text(this.isRegister ? '注册以开始管理您的宠物专属档案' : '登录以继续追踪宠物的健康与轨迹')
            .fontSize(15)
            .fontColor('#86868B')
            .lineHeight(22)
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')
        .margin({ top: 90, bottom: 50 })

        // --- 输入框区域 ---
        Column({ space: 16 }) {
          // 1. 账号/邮箱输入框
          TextInput({ text: this.username, placeholder: '账号或邮箱 / Username or Email' })
            .type(InputType.Normal)
            .placeholderColor('#A1A1A6')
            .fontColor('#1D1D1F')
            .fontSize(16)
            .height(56)
            .backgroundColor('#F5F5F7')
            .borderRadius(16)
            .padding({ left: 20, right: 20 })
            .onChange((value: string) => this.username = value)

          // 2. 密码输入框
          TextInput({ text: this.password, placeholder: '密码 / Password' })
            .type(InputType.Password)
            .placeholderColor('#A1A1A6')
            .fontColor('#1D1D1F')
            .fontSize(16)
            .height(56)
            .backgroundColor('#F5F5F7')
            .borderRadius(16)
            .padding({ left: 20, right: 20 })
            .onChange((value: string) => this.password = value)

          // 3. 验证码输入框 (复用原本的UI风格，采用内嵌按钮设计)
          Row() {
            TextInput({ text: this.verifyCode, placeholder: '验证码 / Code' })
              .type(InputType.Number)
              .maxLength(6)
              .placeholderColor('#A1A1A6')
              .fontColor('#1D1D1F')
              .fontSize(16)
              .height(56)
              .backgroundColor(Color.Transparent) // 透明背景，由外层Row提供灰色背景
              .layoutWeight(1) // 占据剩余空间
              .padding({ left: 20, right: 10 })
              .onChange((value: string) => this.verifyCode = value)

            Text(this.countdown > 0 ? `${this.countdown}s` : '获取验证码')
              .fontColor(this.countdown > 0 ? '#A1A1A6' : '#007AFF')
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .padding({ right: 20, left: 10 })
              .onClick(() => {
                if (this.countdown === 0) {
                  this.sendVerifyCode();
                }
              })
          }
          .width('100%')
          .height(56)
          .backgroundColor('#F5F5F7')
          .borderRadius(16)

          // 4. 忘记密码功能 (仅在登录模式下显示，右对齐)
          if (!this.isRegister) {
            Row() {
              Text('忘记密码？')
                .fontColor('#007AFF')
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .onClick(() => {
                  promptAction.showToast({ message: '跳转至重置密码页面...' });
                  // 这里可以实现路由跳转： router.pushUrl({ url: 'pages/ForgetPassword' });
                })
            }
            .width('100%')
            .justifyContent(FlexAlign.End)
            .padding({ right: 5, top: -4 })
          }
        }
        .width('100%')
        .margin({ bottom: 40 })

        // --- 主操作按钮 (保持原样) ---
        Button(this.isLoading ? "请稍候..." : (this.isRegister ? "注册 / Sign Up" : "登录 / Sign In"))
          .width('100%')
          .height(56)
          .backgroundColor(this.isLoading ? '#ffcfcfd2' : '#acd598')
          .fontColor('#FFFFFF')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .borderRadius(16)
          .enabled(!this.isLoading)
          .shadow({ radius: 15, color: 'rgba(29, 29, 31, 0.2)', offsetY: 8 })
          .onClick(() => {
            this.handleAuth();
          })

        Blank() // 自动撑开中间留白

        // --- 底部切换模式文本 (保持原样) ---
        Row() {
          Text(this.isRegister ? '已有账号？ ' : '还没账号？ ')
            .fontColor('#86868B')
            .fontSize(14)
          Text(this.isRegister ? '立即登录' : '创建账号')
            .fontColor('#007AFF')
            .fontSize(14)
            .fontWeight(FontWeight.Bold)
            .padding({ top: 10, bottom: 10 })
            .onClick(() => {
              this.isRegister = !this.isRegister;
              this.password = '';
              this.verifyCode = '';
            })
        }
        .margin({ bottom: 40 })

      }
      .width('100%')
      .height('100%')
      .padding({ left: 32, right: 32 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#FFFFFF')
  }
}
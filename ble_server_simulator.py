import asyncio
import logging
from bless import (
    BlessServer,
    BlessGATTCharacteristic,
    GATTCharacteristicProperties,
    GATTAttributePermissions
)

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)

# 模拟一个常见的 BLE 串口服务 (例如 HM-10/AT-09 默认的)
SERVICE_UUID = "0000ffe0-0000-1000-8000-00805f9b34fb"
CHAR_UUID = "0000ffe1-0000-1000-8000-00805f9b34fb"

def read_request(request):
    logger.info("手机读取了数据")
    return b"Hello iOS"

def write_request(request):
    try:
        command = request.value.decode('utf-8')
        logger.info(f"收到手机发来的原始指令: {command}")
        
        if command == 'F':
            print("🚗 [执行] 小车动作：前进")
        elif command == 'B':
            print("🚗 [执行] 小车动作：后退")
        elif command == 'L':
            print("🚗 [执行] 小车动作：左转")
        elif command == 'R':
            print("🚗 [执行] 小车动作：右转")
        elif command == 'S':
            print("🛑 [执行] 小车动作：停止")
        else:
            print(f"❓ [执行] 未知指令: {command}")
    except Exception as e:
        logger.error(f"解析指令失败: {e}")

async def run():
    # 初始化服务器
    server = BlessServer(name="Win_Car_Simulator")
    
    # 添加服务
    await server.add_new_service(SERVICE_UUID)
    
    # 添加特征值 (允许读、写)
    char_flags = (
        GATTCharacteristicProperties.read |
        GATTCharacteristicProperties.write |
        GATTCharacteristicProperties.write_without_response
    )
    permissions = (
        GATTAttributePermissions.readable |
        GATTAttributePermissions.writeable
    )
    
    await server.add_new_characteristic(
        SERVICE_UUID,
        CHAR_UUID,
        char_flags,
        None,
        permissions,
        "Car Control Channel"
    )
    
    # 注册回调
    server.get_characteristic(CHAR_UUID).value = b"Init"
    server.read_request_func = read_request
    server.write_request_func = write_request
    
    # 开始广播
    logger.info("开始广播 BLE 信号...")
    await server.start()
    logger.info("✅ 模拟器已启动！现在你可以在手机上搜索名为 'Win_Car_Simulator' 的蓝牙设备。")
    
    try:
        # 保持运行
        while True:
            await asyncio.sleep(1)
    except KeyboardInterrupt:
        logger.info("正在停止模拟器...")
        await server.stop()

if __name__ == "__main__":
    asyncio.run(run())

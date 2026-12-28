// SPDX-License-Identifier: GPL-2.0
/*
 * Zyxel NAS520 board MCU hwmon driver.
 *
 * The 8051 MCU at I2C bus 0 address 0x0a exposes:
 *   reg 0x07 - temperature in degrees Celsius
 *   reg 0x08 - fan tachometer raw register
 *
 * The MCU is only read by this driver.
 *
 * The tachometer register is exposed as a custom read-only sysfs attribute
 * `fan1_raw` on the hwmon device, NOT as the standard hwmon `fan1_input`:
 * standard hwmon fan values are RPM, and the conversion from the raw MCU
 * tachometer byte to RPM is not documented, so publishing the raw byte as
 * RPM would be misleading. Only the temperature is exposed through the
 * standard hwmon channels.
 */
#include <linux/err.h>
#include <linux/hwmon.h>
#include <linux/i2c.h>
#include <linux/init.h>
#include <linux/module.h>
#include <linux/sysfs.h>

#define NAS520_MCU_I2C_BUS	0
#define NAS520_MCU_ADDR		0x0a
#define NAS520_MCU_REG_TEMP	0x07
#define NAS520_MCU_REG_TACH	0x08

static umode_t nas520_is_visible(const void *drvdata,
				 enum hwmon_sensor_types type,
				 u32 attr, int channel)
{
	switch (type) {
	case hwmon_temp:
		if (attr == hwmon_temp_input || attr == hwmon_temp_label)
			return 0444;
		break;
	default:
		break;
	}
	return 0;
}

static int nas520_read(struct device *dev, enum hwmon_sensor_types type,
		       u32 attr, int channel, long *val)
{
	struct i2c_client *client = dev_get_drvdata(dev);
	int ret;

	switch (type) {
	case hwmon_temp:
		if (attr != hwmon_temp_input)
			return -EOPNOTSUPP;
		ret = i2c_smbus_read_byte_data(client, NAS520_MCU_REG_TEMP);
		if (ret < 0)
			return ret;
		*val = (long)ret * 1000;
		return 0;
	default:
		return -EOPNOTSUPP;
	}
}

static int nas520_read_string(struct device *dev,
			      enum hwmon_sensor_types type,
			      u32 attr, int channel, const char **str)
{
	switch (type) {
	case hwmon_temp:
		if (attr == hwmon_temp_label) {
			*str = "Board (MCU)";
			return 0;
		}
		break;
	default:
		break;
	}
	return -EOPNOTSUPP;
}

static const struct hwmon_ops nas520_hwmon_ops = {
	.is_visible = nas520_is_visible,
	.read = nas520_read,
	.read_string = nas520_read_string,
};

static const struct hwmon_channel_info * const nas520_hwmon_info[] = {
	HWMON_CHANNEL_INFO(temp, HWMON_T_INPUT | HWMON_T_LABEL),
	NULL
};

static const struct hwmon_chip_info nas520_chip_info = {
	.ops = &nas520_hwmon_ops,
	.info = nas520_hwmon_info,
};

/*
 * Raw fan tachometer byte (MCU register 0x08), read-only custom attribute.
 * Deliberately not a standard hwmon fan channel: hwmon fan values are RPM
 * and the RPM conversion for this MCU register is not documented.
 */
static ssize_t fan1_raw_show(struct device *dev,
			     struct device_attribute *attr, char *buf)
{
	struct i2c_client *client = dev_get_drvdata(dev);
	int ret;

	ret = i2c_smbus_read_byte_data(client, NAS520_MCU_REG_TACH);
	if (ret < 0)
		return ret;

	return sysfs_emit(buf, "%d\n", ret);
}
static DEVICE_ATTR_RO(fan1_raw);

static struct attribute *nas520_fan_attrs[] = {
	&dev_attr_fan1_raw.attr,
	NULL
};

static const struct attribute_group nas520_fan_group = {
	.attrs = nas520_fan_attrs,
};

static const struct attribute_group *nas520_fan_groups[] = {
	&nas520_fan_group,
	NULL
};

static int nas520_probe(struct i2c_client *client)
{
	struct device *hwmon_dev;

	hwmon_dev = devm_hwmon_device_register_with_info(&client->dev,
							 "nas520_mcu",
							 client,
							 &nas520_chip_info,
							 nas520_fan_groups);
	if (IS_ERR(hwmon_dev))
		return PTR_ERR(hwmon_dev);

	return 0;
}

static void nas520_remove(struct i2c_client *client)
{
}

static const struct i2c_device_id nas520_id[] = {
	{ "nas520-mcu", 0 },
	{ }
};
MODULE_DEVICE_TABLE(i2c, nas520_id);

static struct i2c_driver nas520_driver = {
	.driver = {
		.name = "nas520-mcu",
	},
	.probe = nas520_probe,
	.remove = nas520_remove,
	.id_table = nas520_id,
};

static struct i2c_client *nas520_client;

static int __init nas520_mcu_hwmon_init(void)
{
	struct i2c_adapter *adap;
	struct i2c_board_info info = {
		I2C_BOARD_INFO("nas520-mcu", NAS520_MCU_ADDR),
	};
	int ret;

	ret = i2c_add_driver(&nas520_driver);
	if (ret)
		return ret;

	adap = i2c_get_adapter(NAS520_MCU_I2C_BUS);
	if (!adap) {
		i2c_del_driver(&nas520_driver);
		return -ENODEV;
	}

	nas520_client = i2c_new_client_device(adap, &info);
	i2c_put_adapter(adap);
	if (IS_ERR(nas520_client)) {
		ret = PTR_ERR(nas520_client);
		nas520_client = NULL;
		i2c_del_driver(&nas520_driver);
		return ret;
	}

	return 0;
}

static void __exit nas520_mcu_hwmon_exit(void)
{
	if (nas520_client) {
		i2c_unregister_device(nas520_client);
		nas520_client = NULL;
	}
	i2c_del_driver(&nas520_driver);
}

module_init(nas520_mcu_hwmon_init);
module_exit(nas520_mcu_hwmon_exit);

MODULE_SOFTDEP("pre: i2c_ls1024a");
MODULE_DESCRIPTION("Zyxel NAS520 MCU hwmon driver");
MODULE_LICENSE("GPL");

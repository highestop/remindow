# 原创图标源文件

本项目原创几何：两条竖向边界表示时间窗口，白色完成路径与右侧边界相交。图形没有引用第三方图标库。

- `AppIcon.svg`：静态完整图形；`symbol.svg`：透明前景。
- `generate.py`：原创几何与渲染脚本，依赖 `Pillow`、`resvg-py` 和 macOS `iconutil`。
- `LICENSE.txt`：原创来源与项目使用说明。

复现：`python3 Resources/icon-source/generate.py --output <目标目录>`；将生成的 `AppIcon.icns` 复制到 `Resources/`。当前使用静态 ICNS，未宣称 Icon Composer 原生效果。

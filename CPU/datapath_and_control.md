# 16位多周期 CPU 设计: 数据通路与控制逻辑分析

根据实验任务要求，设计包含 8 条指令（`ADDU`, `SUBU`, `XOR`, `ADDIU`, `LW`, `SW`, `BNEZ`, `JR`）的多周期数据通路和控制器。

### 指令编码总表

| 指令 | 类型 | 编码 | 功能 |
|:---|:---|:---|:---|
| ADDU | R型 | `11100 rx ry rz 01` | R[rz] ← R[rx] + R[ry] |
| SUBU | R型 | `11100 rx ry rz 11` | R[rz] ← R[rx] - R[ry] |
| XOR | R型 | `11101 rx ry 01110` | R[rx] ← R[rx] ⊕ R[ry] |
| ADDIU | I型 | `01001 rx imm8` | R[rx] ← R[rx] + SignExt(imm8) |
| LW | I型 | `10011 rx ry imm5` | R[ry] ← MEM[R[rx] + SignExt(imm5)] |
| SW | I型 | `11011 rx ry imm5` | MEM[R[rx] + SignExt(imm5)] ← R[ry] |
| BNEZ | I型 | `00101 rx imm8` | if R[rx]≠0: PC ← PC + SignExt(imm8) |
| JR | J型 | `11101 rx 00000000` | PC ← R[rx] |

> **注意**: XOR 与 JR 共享 opcode `11101`，通过 funct 字段区分：XOR 的 IR[4:0]=`01110`，JR 的 IR[7:0]=`00000000`。XOR 结果写回 **rx**（非 rz）。R0 硬连线为 0。

## 1. 指令流程分析 (IF, ID, EX, MEM, WB)

所有的指令都要经过以下五个基本阶段。由于不同指令的阶段操作不同，状态机会根据译码结果在各阶段之间进行跳转。

### 1.1 取指周期 (IF - Instruction Fetch)
所有指令的第一步都是从内存中取出指令。
* `MAR <- PC`
* `IR <- MEM[MAR]`
* `PC <- PC + 1` (Thinpad 使用字寻址，一条指令占 1 个字，因此 PC 每次加 1)

### 1.2 译码周期 (ID - Instruction Decode)
控制器对 IR 中的指令进行译码，并预取寄存器操作数。
* `A <- Reg[rx]` (对于 R型 和 I型，rx通常为源寄存器1，对于 J 型可能无意义或作为跳转地址)
* `B <- Reg[ry]` (对于 R型 为源寄存器2，对于 I型的 SW/LW 为源操作数或目标)
* `ALUOut <- PC + Sign_extend(imm)` (提前计算可能的分支跳转目标，尽管并不是每条指令都用得上)

### 1.3 执行周期 (EX - Execute)
根据不同指令，此周期的操作分化：
* **R 型 (`ADDU`, `SUBU`, `XOR`)**: 
  `ALUOut <- A op B` (op 可以是 +, -, ⊕)
* **I 型算术 (`ADDIU`)**:
  `ALUOut <- A + Sign_extend(imm8)`
* **I 型访存 (`LW`, `SW`)**:
  `ALUOut <- A + Sign_extend(imm5)` (计算内存有效地址)
* **I 型分支 (`BNEZ`)**:
  `if (A != 0) then PC <- ALUOut` (之前算好的目标地址)
* **J 型跳转 (`JR`)**:
  `PC <- A` (将寄存器 rx 的值直接赋给 PC)

### 1.4 访存周期 (MEM - Memory Access)
只有访存指令和分支指令在这个周期可能活跃，其他算术指令跳过此周期或进入写回：
* **`LW`**: `MDR <- MEM[ALUOut]`
* **`SW`**: `MEM[ALUOut] <- B`

### 1.5 写回周期 (WB - Write Back)
将结果写回寄存器堆。注意 R0 硬连线为 0，写入 R0 被忽略。
* **R 型 (`ADDU`, `SUBU`)**: `Reg[rz] <- ALUOut`
* **R 型 (`XOR`)**: `Reg[rx] <- ALUOut` (XOR 写回 rx)
* **I 型算术 (`ADDIU`)**: `Reg[rx] <- ALUOut` (结果写入 rx)
* **I 型访存 (`LW`)**: `Reg[ry] <- MDR` (结果写入 ry)

---

## 2. 逐一合并数据通路与设计理由

1. **基础部件搭建 (PC 与 Memory)**：
   我们需要 `PC` 寄存器来保存当前指令地址，需要 `Memory` (RAM1) 接口来读写指令和数据。为了解决结构冲突（冯诺依曼结构中指令和数据共用一个存储器），我们必须使用多周期设计：在 IF 阶段用 `PC` 驱动内存地址线，在 MEM 阶段用 `ALUOut` 驱动内存地址线。这就需要一个多路选择器 (MUX) 来选择送往 `MAR` 的地址源 (`PC` 或 `ALUOut`)。

2. **添加寄存器堆 (RegFile)**：
   指令执行需要读写寄存器。我们添加一个 8x16 位的寄存器堆。**R0 硬连线为 0**（MIPS 风格），写入 R0 被忽略。
   - 读端口 1 的地址总是 `IR[10:8]` (`rx`)。
   - 读端口 2 的地址总是 `IR[7:5]` (`ry`)。
   - 写端口地址可能是 `rz` (`IR[4:2]`，如 ADDU/SUBU/XOR)，也可能是 `rx` (`IR[10:8]`，如 ADDIU)，也可能是 `ry` (`IR[7:5]`，如 LW)。因此在 RegFile 的 Write Register 端口前需要一个 3 选 1 MUX。

3. **添加运算器 (ALU)**：
   ALU 需要支持 `ADD`, `SUB`, `XOR` 操作。
   - ALU 的源操作数 A 来自：`PC`（IF阶段算 PC+1）或寄存器 `A`。需要 2 选 1 MUX。
   - ALU 的源操作数 B 来自：常数 `1`（IF阶段 PC+1）、寄存器 `B`、符号扩展的 `imm[7:0]` (如 ADDIU, BNEZ)、符号扩展的 `imm[4:0]` (如 LW/SW)。需要一个 4 选 1 MUX。

4. **处理分支与跳转 (Branch & Jump)**：
   - `BNEZ` 需要在 `A != 0` 时将 ALUOut 写回 `PC`。
   - `JR` 需要将寄存器 `A` 直接写回 `PC`。
   这要求 `PC` 的输入端有一个 3 选 1 MUX（来源：`ALU` 的计算结果PC+1, `ALUOut` 存放的跳转地址, 寄存器 `A`）。

---

## 3. 控制信号定义真值表 (Micro-Operations)

| 控制信号 | 描述 |
| :--- | :--- |
| `PCWrite` | 允许写入 PC 寄存器 |
| `PCWriteCond`| 当 BNEZ 条件满足时 (A≠0) 允许写入 PC |
| `IorD` | 内存地址来源: 0 = PC, 1 = ALUOut |
| `MemRead` | 允许读取内存 (RAM1_OE) |
| `MemWrite`| 允许写入内存 (RAM1_RW) |
| `IRWrite` | 允许写入指令寄存器 (IR) |
| `MemtoReg`| 写回寄存器的数据源: 00 = ALUOut, 01 = MDR |
| `RegDst` | 写回目标寄存器号: 00 = rz, 01 = rx, 10 = ry |
| `RegWrite`| 允许写入寄存器堆 (R0 除外) |
| `ALUSrcA` | ALU操作数A来源: 0 = PC, 1 = Reg_A |
| `ALUSrcB` | ALU操作数B来源: 00 = Reg_B, 01 = 常数1, 10 = SignExt(imm8), 11 = SignExt(imm5) |
| `ALUOp` | ALU运算类型: 00 = ADD, 01 = SUB, 10 = XOR |
| `PCSource`| PC数据源: 00 = ALU算出的PC+1, 01 = ALUOut(Branch目标), 10 = Reg_A (JR) |

---

## 4. 指令执行过程思考题 (Think Questions)

**以 `LW` 指令为例在数据通路中的流转过程：**
1. **IF**: `PC` 的值通过 MUX (`IorD=0`) 送至内存地址线，控制信号 `MemRead=1`, `IRWrite=1`，内存吐出数据存入 `IR`。同时 ALU 执行 `PC + 1`，结果送回 `PC` (`PCSource=00`, `PCWrite=1`)。
2. **ID**: 译码器识别出 `LW`，并读取寄存器堆 `rx` 的值到 `A`，`ry` 的值到 `B`。同时，ALU 尝试计算分支目标（虽然 LW 用不到），计算结果存入 `ALUOut`。
3. **EX**: 准备计算访存地址。多路选择器将 `A` 选入 ALU 源 A (`ALUSrcA=1`)，将 5位符号扩展的立即数选入 ALU 源 B (`ALUSrcB=11`)，ALU 进行加法操作 (`ALUOp=00`)。结果存入 `ALUOut`。此时 `ALUOut` = `R[rx] + imm`。
4. **MEM**: `ALUOut` 被选入内存地址线 (`IorD=1`)。控制器发出 `MemRead=1`，内存读取的数据暂存到数据寄存器 `MDR` 中。
5. **WB**: 数据写回。将 `MDR` 的内容送入寄存器堆的数据输入端 (`MemtoReg=1`)。选择写回的寄存器编号为 `ry` (`RegDst=10`)，发出写使能 `RegWrite=1`。完成执行，状态机回到 IF。

---

## 5. 演示程序 (ROM 默认 = XOR 加密)

### 任务1: XOR 加密
A={0x0001,0x0002,0x0004} ⊕ B={0x00F0,0x00F0,0x00F0} → C={0x00F1,0x00F2,0x00F4}

```
ADDIU R1,14 / ADDIU R2,17 / ADDIU R3,20 / ADDIU R4,3
Loop: LW R5,R1,0 / LW R6,R2,0 / XOR R5,R6 / SW R3,R5,0
      ADDIU R1,1 / ADDIU R2,1 / ADDIU R3,1 / ADDIU R4,-1
      BNEZ R4,Loop / Halt
```

### 任务2: 数据块搬家 (见 assembly_program.asm)
源{1,2,3,4,5} → 目标区, LW+SW 循环拷贝

### 任务3: 循环计数 (见 assembly_program.asm)
循环10次, MEM[0]=10

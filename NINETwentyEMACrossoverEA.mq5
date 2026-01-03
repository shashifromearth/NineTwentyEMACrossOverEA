//+------------------------------------------------------------------+
//|                              NINETwentyEMACrossoverEA.mq5        |
//|                        Quantum 9/21 EMA Trading System           |
//|                                              shashi ByteBAba LLp |
//+------------------------------------------------------------------+
#property copyright "shashi ByteBAba LLp"
#property link      "https://www.mql5.com"
#property version   "1.00"

#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>
#include <Trade\AccountInfo.mqh>
#include "Include/EMACrossoverHandler.mqh"
#include "Include/AdaptiveResponseManager.mqh"
#include "Include/PositionManagementMatrix.mqh"
#include "Include/AdaptiveParameterCalculator.mqh"

CTrade trade;
CPositionInfo position;
CAccountInfo account;

//+------------------------------------------------------------------+
//| Enumerations                                                     |
//+------------------------------------------------------------------+
enum ENUM_TRAIL_METHOD
{
   TRAIL_EMA,          // EMA Trail
   TRAIL_ATR,          // ATR Trail
   TRAIL_SWING,        // Swing Trail
   TRAIL_HYBRID        // Hybrid Trail
};

enum ENUM_TREND_DIRECTION
{
   TREND_STRONG_BULLISH,    // All TFs aligned up
   TREND_MODERATE_BULLISH,  // 2/3 TFs up
   TREND_NEUTRAL,           // Mixed signals
   TREND_MODERATE_BEARISH,  // 2/3 TFs down
   TREND_STRONG_BEARISH     // All TFs aligned down
};

enum ENUM_MOMENTUM_STATE
{
   MOM_OVERBOUGHT,      // RSI > 70
   MOM_BULLISH_STRONG,   // RSI 60-70, rising
   MOM_BULLISH_WEAK,     // RSI 50-60
   MOM_NEUTRAL,          // RSI 40-60
   MOM_BEARISH_WEAK,     // RSI 30-40
   MOM_BEARISH_STRONG,   // RSI <30, falling
   MOM_OVERSOLD          // RSI < 30
};

enum ENUM_VOLATILITY_REGIME
{
   VOL_VERY_LOW,    // ATR < 30% of average
   VOL_LOW,         // ATR 30-70% of average
   VOL_NORMAL,      // ATR 70-130% of average
   VOL_HIGH,        // ATR 130-200% of average
   VOL_EXTREME      // ATR > 200% of average
};

//+------------------------------------------------------------------+
//| Input Parameters                                                 |
//+------------------------------------------------------------------+
// ===== CORE EMA SETTINGS =====
input group "=== Moving Average Configuration ==="
input int      FastEMA_Period    = 9;       // Fast EMA Period
input int      SlowEMA_Period    = 21;      // Slow EMA Period
input ENUM_APPLIED_PRICE MA_Price = PRICE_CLOSE; // EMA Price Source
input double   MinEMASeparation  = 0.0003;  // Minimum EMA Separation (pips)

// ===== MULTI-TIMEFRAME SETTINGS =====
input group "=== Multi-Timeframe Analysis ==="
input bool     UseMultiTF        = true;    // Use Multi-Timeframe Analysis
input ENUM_TIMEFRAMES TF_Operational = PERIOD_M15; // Operational TF (Entry)
input ENUM_TIMEFRAMES TF_Tactical = PERIOD_H1;     // Tactical TF (Direction)
input ENUM_TIMEFRAMES TF_Strategic = PERIOD_H4;    // Strategic TF (Trend)
input int      ConfluenceMin     = 2;       // Minimum TFs Aligned (2/3)

// ===== ENTRY FILTERS =====
input group "=== Entry Conditions ==="
input bool     UseRSIFilter      = true;    // Use RSI Momentum Filter
input int      RSI_Period        = 14;      // RSI Period
input int      RSI_Upper         = 65;      // RSI Upper Limit (No Longs Above)
input int      RSI_Lower         = 35;      // RSI Lower Limit (No Shorts Below)
input bool     VolumeFilter      = true;    // Require Volume Confirmation
input double   MinVolumeRatio    = 1.5;     // Minimum Volume Surge Ratio
input bool     UseKeltnerChannel = true;    // Use Keltner Channel Filter
input int      KeltnerPeriod     = 20;      // Keltner Channel Period
input double   KeltnerMultiplier = 2.0;     // Keltner Channel Multiplier

// ===== RISK MANAGEMENT =====
input group "=== Quantum Risk Control ==="
input double   BaseRiskPercent   = 1.0;     // Base Risk Per Trade (%)
input bool     UseKellyCriterion = true;    // Use Kelly Criterion
input double   MaxRiskPerTrade   = 3.0;     // Maximum Risk Per Trade (%)
input bool     AllowPyramiding   = true;    // Allow Position Pyramiding
input int      MaxPyramidLevels  = 3;       // Maximum Pyramid Levels
input double   PyramidMultiplier = 0.5;     // Pyramid Size Multiplier

// ===== EXIT STRATEGY =====
input group "=== Profit Optimization ==="
input bool     ScaleOutProfits   = true;    // Scale Out Profits
input int      ScaleOutLevels    = 4;       // Number of Profit Targets
input double   TP1_RR            = 1.0;     // TP1 Risk:Reward Ratio
input double   TP2_RR            = 1.5;     // TP2 Risk:Reward Ratio
input double   TP3_RR            = 2.0;     // TP3 Risk:Reward Ratio
input double   TP4_RR            = 3.0;     // TP4 Risk:Reward Ratio
input bool     UseTrailingStop   = true;    // Use Trailing Stop
input double   TrailStart        = 1.5;     // Start Trail at (× Risk Profit)
input ENUM_TRAIL_METHOD TrailMethod = TRAIL_EMA; // Trailing Method

// ===== MARKET FILTERS =====
input group "=== Market Conditions ==="
input bool     FilterBySession   = true;    // Filter by Trading Session
input int      BestTradingHourStart = 7;     // Best Trading Hour Start
input int      BestTradingHourEnd = 22;      // Best Trading Hour End
input bool     AvoidNews         = false;   // Avoid High-Impact News
input int      NewsBuffer        = 30;      // News Buffer (minutes)
input bool     FridayCloseRule   = true;    // Close Trades Before Weekend
input int      FridayCloseHour   = 20;      // Friday Close Hour (UTC)

// ===== PERFORMANCE OPTIMIZATION =====
input group "=== Adaptive Learning ==="
input bool     AdaptiveMode      = true;    // Adaptive Parameter Mode
input int      OptimizationDays  = 30;      // Optimization Lookback (days)
input bool     ReduceAfterLoss   = true;    // Reduce Size After Losses
input int      ConsecutiveLosses = 2;       // Consecutive Losses to Trigger
input double   ReductionFactor   = 0.7;     // Size Reduction Factor

// ===== ADVANCED FEATURES =====
input group "=== Advanced Features ==="
input bool     TimeBasedExits    = true;    // Time-Based Position Decay
input int      MaxTradeDuration  = 120;     // Max Trade Duration (bars)
input bool     UseATRStop        = true;    // Use ATR-Based Stops
input int      ATR_Period        = 14;      // ATR Period
input double   ATR_StopMultiplier = 1.5;     // ATR Stop Multiplier

// ===== RISK CONTROLS =====
input group "=== Circuit Breakers ==="
input double   MaxDailyLoss      = 5.0;     // Max Daily Loss (%)
input double   MaxWeeklyLoss     = 8.0;     // Max Weekly Loss (%)
input double   MaxDrawdown       = 12.0;    // Max Drawdown (%)
input int      MaxOpenTrades     = 5;       // Maximum Open Trades

//+------------------------------------------------------------------+
//| Global Variables                                                 |
//+------------------------------------------------------------------+
int handleFastEMA[], handleSlowEMA[];
int handleRSI[], handleATR[], handleKeltner[];
int handleVolume[];

double fastEMA[], slowEMA[];
double rsi[], atr[], keltnerUpper[], keltnerMiddle[], keltnerLower[];
long volData[];

datetime lastBarTime = 0;
int consecutiveLosses = 0;
double dailyProfit = 0;
double weeklyProfit = 0;
datetime weekStart = 0;
double accountStartBalance = 0;

// Performance tracking
int totalTrades = 0;
int winningTrades = 0;
double totalProfit = 0;
double totalLoss = 0;
double maxDrawdown = 0;
double peakBalance = 0;

// Class system globals
CEMACrossoverHandler* g_handler = NULL;
CAdaptiveResponseManager* g_responseManager = NULL;
CPositionManagementMatrix* g_positionMatrix = NULL;
CAdaptiveParameterCalculator* g_paramCalculator = NULL;
SCrossoverDecision g_entryDecision;
bool g_entryDecisionValid = false;
int handleMACD = INVALID_HANDLE;
int handleRSI_Class = INVALID_HANDLE;
int handleATR_Class = INVALID_HANDLE;
int handleVolume_Class = INVALID_HANDLE;

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
  {
   // Initialize arrays for multiple timeframes
   ArrayResize(handleFastEMA, 3);
   ArrayResize(handleSlowEMA, 3);
   ArrayResize(handleRSI, 3);
   ArrayResize(handleATR, 3);
   ArrayResize(handleKeltner, 3);
   ArrayResize(handleVolume, 3);
   
   ArrayResize(fastEMA, 3);
   ArrayResize(slowEMA, 3);
   ArrayResize(rsi, 3);
   ArrayResize(atr, 3);
   ArrayResize(keltnerUpper, 3);
   ArrayResize(keltnerMiddle, 3);
   ArrayResize(keltnerLower, 3);
   ArrayResize(volData, 3);
   
   // Initialize indicators for current timeframe
   ENUM_TIMEFRAMES timeframes[3] = {TF_Operational, TF_Tactical, TF_Strategic};
   
   for(int i = 0; i < 3; i++)
   {
      handleFastEMA[i] = iMA(_Symbol, timeframes[i], FastEMA_Period, 0, MODE_EMA, MA_Price);
      handleSlowEMA[i] = iMA(_Symbol, timeframes[i], SlowEMA_Period, 0, MODE_EMA, MA_Price);
      
      if(handleFastEMA[i] == INVALID_HANDLE || handleSlowEMA[i] == INVALID_HANDLE)
      {
         Print("Error creating EMA indicators: ", GetLastError());
         return(INIT_FAILED);
      }
      
      if(UseRSIFilter)
      {
         handleRSI[i] = iRSI(_Symbol, timeframes[i], RSI_Period, PRICE_CLOSE);
         if(handleRSI[i] == INVALID_HANDLE)
         {
            Print("Error creating RSI indicator: ", GetLastError());
            return(INIT_FAILED);
         }
      }
      
      if(UseATRStop)
      {
         handleATR[i] = iATR(_Symbol, timeframes[i], ATR_Period);
         if(handleATR[i] == INVALID_HANDLE)
         {
            Print("Error creating ATR indicator: ", GetLastError());
            return(INIT_FAILED);
         }
      }
      
      if(UseKeltnerChannel)
      {
         // Keltner Channel = EMA ± (ATR × Multiplier)
         handleKeltner[i] = handleSlowEMA[i]; // Using slow EMA as middle
         if(handleKeltner[i] == INVALID_HANDLE)
         {
            Print("Error creating Keltner Channel: ", GetLastError());
            return(INIT_FAILED);
         }
      }
      
      if(VolumeFilter)
      {
         handleVolume[i] = iVolumes(_Symbol, timeframes[i], VOLUME_TICK);
         if(handleVolume[i] == INVALID_HANDLE)
         {
            Print("Error creating Volume indicator: ", GetLastError());
            return(INIT_FAILED);
         }
      }
   }
   
   // Set trade parameters
   trade.SetExpertMagicNumber(999999);
   trade.SetDeviationInPoints(10);
   trade.SetTypeFilling(ORDER_FILLING_FOK);
   trade.SetAsyncMode(false);
   handleRSI_Class = iRSI(_Symbol, TF_Operational, RSI_Period, PRICE_CLOSE);
   if(handleRSI_Class == INVALID_HANDLE)
      Print("Warning: RSI handle for classifier failed: ", GetLastError());
   handleATR_Class = iATR(_Symbol, TF_Operational, ATR_Period);
   if(handleATR_Class == INVALID_HANDLE)
      Print("Warning: ATR handle for classifier failed: ", GetLastError());
   handleVolume_Class = iVolumes(_Symbol, TF_Operational, VOLUME_TICK);
   if(handleVolume_Class == INVALID_HANDLE)
      Print("Warning: Volume handle for classifier failed: ", GetLastError());
   handleMACD = iMACD(_Symbol, TF_Operational, 12, 26, 9, PRICE_CLOSE);
   if(handleMACD == INVALID_HANDLE)
   {
      Print("Warning: MACD handle creation failed: ", GetLastError());
   }
   g_handler = new CEMACrossoverHandler();
   if(!g_handler.Initialize(_Symbol, TF_Operational,
                             handleFastEMA[0], handleSlowEMA[0],
                             handleRSI_Class, handleVolume_Class, handleATR_Class,
                             handleMACD, TF_Tactical))
   {
      Print("Failed to initialize EMA Crossover Handler");
      return(INIT_FAILED);
   }
   g_responseManager = new CAdaptiveResponseManager();
   if(!g_responseManager.Initialize(_Symbol, TF_Operational,
                                     g_handler.GetTouchClassifier(),
                                     g_handler.GetRecoveryAnalyzer(),
                                     &trade))
   {
      Print("Failed to initialize Adaptive Response Manager");
      return(INIT_FAILED);
   }
   g_positionMatrix = new CPositionManagementMatrix();
   if(!g_positionMatrix.Initialize(_Symbol, TF_Operational,
                                    &trade, &position,
                                    g_handler.GetRecoveryAnalyzer()))
   {
      Print("Failed to initialize Position Management Matrix");
      return(INIT_FAILED);
   }
   g_paramCalculator = new CAdaptiveParameterCalculator();
   if(!g_paramCalculator.Initialize(_Symbol, TF_Operational,
                                     handleATR_Class,
                                     g_handler.GetRecoveryAnalyzer()))
   {
      Print("Failed to initialize Adaptive Parameter Calculator");
      return(INIT_FAILED);
   }
   g_handler.SetResponseManager(g_responseManager);
   g_handler.SetPositionMatrix(g_positionMatrix);
   g_handler.SetParameterCalculator(g_paramCalculator);
   
   // Initialize tracking
   accountStartBalance = account.Balance();
   peakBalance = accountStartBalance;
   weekStart = iTime(_Symbol, PERIOD_W1, 0);
   dailyProfit = 0;
   weeklyProfit = 0;
   
   Print("NINETwentyEMACrossoverEA initialized successfully");
   Print("Account Balance: ", accountStartBalance);
   Print("Base Risk: ", BaseRiskPercent, "%");
   
   return(INIT_SUCCEEDED);
  }

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   // Release indicator handles
   for(int i = 0; i < 3; i++)
   {
      if(handleFastEMA[i] != INVALID_HANDLE) IndicatorRelease(handleFastEMA[i]);
      if(handleSlowEMA[i] != INVALID_HANDLE) IndicatorRelease(handleSlowEMA[i]);
      if(handleRSI[i] != INVALID_HANDLE) IndicatorRelease(handleRSI[i]);
      if(handleATR[i] != INVALID_HANDLE) IndicatorRelease(handleATR[i]);
      if(handleKeltner[i] != INVALID_HANDLE) IndicatorRelease(handleKeltner[i]);
      if(handleVolume[i] != INVALID_HANDLE) IndicatorRelease(handleVolume[i]);
   }
   if(handleMACD != INVALID_HANDLE) IndicatorRelease(handleMACD);
   if(handleRSI_Class != INVALID_HANDLE) IndicatorRelease(handleRSI_Class);
   if(handleATR_Class != INVALID_HANDLE) IndicatorRelease(handleATR_Class);
   if(handleVolume_Class != INVALID_HANDLE) IndicatorRelease(handleVolume_Class);
   if(g_handler != NULL) delete g_handler;
   if(g_responseManager != NULL) delete g_responseManager;
   if(g_positionMatrix != NULL) delete g_positionMatrix;
   if(g_paramCalculator != NULL) delete g_paramCalculator;
   
   Print("NINETwentyEMACrossoverEA deinitialized. Reason: ", reason);
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
  {
   // Check for new bar
   datetime currentBarTime = iTime(_Symbol, PERIOD_CURRENT, 0);
   bool isNewBar = (currentBarTime != lastBarTime);
   
   if(isNewBar)
   {
      lastBarTime = currentBarTime;
      
      // Update performance tracking
      UpdatePerformanceTracking();
      
      // Check circuit breakers
      if(!CheckCircuitBreakers())
      {
         return; // Trading halted
      }
      
      // Check Friday close rule
      if(FridayCloseRule && IsFridayCloseTime())
      {
         CloseAllPositions("Friday Close Rule");
         return;
      }
   }
   
   // Update indicator buffers
   if(!UpdateIndicators())
   {
      return;
   }
   
   // Manage existing positions - ONLY on new bars to prevent stack overflow
   if(g_handler != NULL && isNewBar)
   {
      int posCount = PositionsTotal();
      for(int i = posCount - 1; i >= 0; i--)
      {
         ulong ticket = PositionGetTicket(i);
         if(ticket <= 0) continue;
         if(!position.SelectByTicket(ticket)) continue;
         if(position.Symbol() != _Symbol) continue;
         if(position.Magic() != 999999) continue;
         
         // Process EMA touch/crossover behavior for existing position (heavy analysis - only on new bars)
         SCrossoverDecision positionDecision = g_handler.ProcessEMATouch(ticket);
         
         // Execute adaptive position adjustments
         if(positionDecision.ShouldReduce || positionDecision.ShouldExit)
         {
            g_handler.ExecuteDecision(ticket, positionDecision);
         }
      }
   }
   
   // Traditional position management (trailing stops, time exits, etc.) - can run every tick
   int posCount2 = PositionsTotal();
   for(int i = posCount2 - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket <= 0) continue;
      if(!position.SelectByTicket(ticket)) continue;
      if(position.Symbol() != _Symbol) continue;
      if(position.Magic() != 999999) continue;
      
      ManageIndividualPosition(ticket);
   }
   
   // Check for new entry signals - ONLY on new bars
   if(isNewBar && CountOpenPositions() < MaxOpenTrades && g_handler != NULL)
   {
      SCrossoverDecision entryDecision = g_handler.ProcessEMACrossover();
      g_entryDecision = entryDecision;
      g_entryDecisionValid = true;
      
      // Use decision from handler (already validated) - no duplicate validation
      if(entryDecision.ShouldEnter && entryDecision.ConfidenceScore > 70.0)
      {
         // Determine direction from multi-timeframe analysis
         ENUM_TREND_DIRECTION trend = AnalyzeMultiTimeframe();
         if(trend == TREND_STRONG_BULLISH || trend == TREND_MODERATE_BULLISH)
            OpenLongPosition(entryDecision);
         else if(trend == TREND_STRONG_BEARISH || trend == TREND_MODERATE_BEARISH)
            OpenShortPosition(entryDecision);
      }
   }
   else if(!isNewBar)
   {
      g_entryDecisionValid = false;
   }
}

//+------------------------------------------------------------------+
//| Update indicator buffers                                         |
//+------------------------------------------------------------------+
bool UpdateIndicators()
{
   ENUM_TIMEFRAMES timeframes[3] = {TF_Operational, TF_Tactical, TF_Strategic};
   
   for(int i = 0; i < 3; i++)
   {
      // Copy EMA values
      double fast[2], slow[2];
      if(CopyBuffer(handleFastEMA[i], 0, 0, 2, fast) <= 0) return false;
      if(CopyBuffer(handleSlowEMA[i], 0, 0, 2, slow) <= 0) return false;
      
      fastEMA[i] = fast[1];
      slowEMA[i] = slow[1];
      
      // Copy RSI
      if(UseRSIFilter)
      {
         double rsiBuffer[2];
         if(CopyBuffer(handleRSI[i], 0, 0, 2, rsiBuffer) <= 0) return false;
         rsi[i] = rsiBuffer[1];
      }
      
      // Copy ATR
      if(UseATRStop)
      {
         double atrBuffer[2];
         if(CopyBuffer(handleATR[i], 0, 0, 2, atrBuffer) <= 0) return false;
         atr[i] = atrBuffer[1];
      }
      
      // Calculate Keltner Channel
      if(UseKeltnerChannel)
      {
         double middle[2];
         if(CopyBuffer(handleSlowEMA[i], 0, 0, 2, middle) <= 0) return false;
         keltnerMiddle[i] = middle[1];
         
         if(UseATRStop && i < ArraySize(atr))
         {
            keltnerUpper[i] = keltnerMiddle[i] + (atr[i] * KeltnerMultiplier);
            keltnerLower[i] = keltnerMiddle[i] - (atr[i] * KeltnerMultiplier);
         }
      }
      
      // Copy Volume
      if(VolumeFilter)
      {
      double volBuffer[2];
      if(CopyBuffer(handleVolume[i], 0, 0, 2, volBuffer) <= 0) return false;
      volData[i] = (long)volBuffer[1];
      }
   }
   
   return true;
}

//+------------------------------------------------------------------+
//| Analyze multi-timeframe trend                                    |
//+------------------------------------------------------------------+
ENUM_TREND_DIRECTION AnalyzeMultiTimeframe()
{
   int bullishCount = 0;
   int bearishCount = 0;
   
   for(int i = 0; i < 3; i++)
   {
      if(fastEMA[i] > slowEMA[i])
         bullishCount++;
      else if(fastEMA[i] < slowEMA[i])
         bearishCount++;
   }
   
   if(bullishCount == 3)
      return TREND_STRONG_BULLISH;
   else if(bullishCount == 2)
      return TREND_MODERATE_BULLISH;
   else if(bearishCount == 3)
      return TREND_STRONG_BEARISH;
   else if(bearishCount == 2)
      return TREND_MODERATE_BEARISH;
   else
      return TREND_NEUTRAL;
}

// REMOVED: CheckEntrySignals() - DUPLICATE CODE
// Entry signals are now handled directly in OnTick() using OOP handler
// This eliminates duplicate validation and reduces stack usage

//+------------------------------------------------------------------+
//| Check if valid LONG signal                                       |
//+------------------------------------------------------------------+
bool IsValidLongSignal()
{
   int tf = 0; // Operational timeframe
   
   // Layer 1: EMA Crossover
   if(fastEMA[tf] <= slowEMA[tf])
      return false;
   
   // Check for recent crossover (within last 3 bars)
   double fastPrevArr[1], slowPrevArr[1];
   ArrayInitialize(fastPrevArr, 0.0);
   ArrayInitialize(slowPrevArr, 0.0);
   if(CopyBuffer(handleFastEMA[tf], 0, 2, 1, fastPrevArr) <= 0) return false;
   if(CopyBuffer(handleSlowEMA[tf], 0, 2, 1, slowPrevArr) <= 0) return false;
   double fastPrev = fastPrevArr[0], slowPrev = slowPrevArr[0];
   
   bool recentCrossover = (fastPrev <= slowPrev && fastEMA[tf] > slowEMA[tf]);
   
   // Check EMA separation
   double separation = (fastEMA[tf] - slowEMA[tf]) / _Point;
   if(separation < MinEMASeparation / _Point)
      return false;
   
   // Layer 2: Keltner Channel Alignment
   if(UseKeltnerChannel)
   {
      double currentPrice = iClose(_Symbol, TF_Operational, 0);
      if(currentPrice <= keltnerMiddle[tf])
         return false;
      if(currentPrice >= keltnerUpper[tf] * 0.98) // Too close to upper band
         return false;
   }
   
   // Layer 3: RSI Filter
   if(UseRSIFilter)
   {
      if(rsi[tf] >= RSI_Upper)
         return false;
      if(rsi[tf] < 40) // Too oversold, wait for bounce
         return false;
      
      // Check if RSI is rising
      double rsiPrevArr[1]; ArrayInitialize(rsiPrevArr,0.0);
      if(CopyBuffer(handleRSI[tf], 0, 1, 1, rsiPrevArr) <= 0) return false;
      if(rsi[tf] < rsiPrevArr[0] && rsi[tf] < 50) // Not rising from oversold
         return false;
   }
   
   // Layer 4: Volume Confirmation
   if(VolumeFilter)
   {
      double avgVolume = CalculateAverageVolume(tf, 20);
      if(volData[tf] < avgVolume * MinVolumeRatio)
         return false;
   }
   
   // Layer 5: Price Action
   if(!PriceActionConfirmsLong())
      return false;
   
   return true;
}

//+------------------------------------------------------------------+
//| Check if valid SHORT signal                                      |
//+------------------------------------------------------------------+
bool IsValidShortSignal()
{
   int tf = 0; // Operational timeframe
   
   // Layer 1: EMA Crossover
   if(fastEMA[tf] >= slowEMA[tf])
      return false;
   
   // Check for recent crossover
   double fastPrevArr[1], slowPrevArr[1];
   ArrayInitialize(fastPrevArr,0.0); ArrayInitialize(slowPrevArr,0.0);
   if(CopyBuffer(handleFastEMA[tf], 0, 2, 1, fastPrevArr) <= 0) return false;
   if(CopyBuffer(handleSlowEMA[tf], 0, 2, 1, slowPrevArr) <= 0) return false;
   double fastPrev = fastPrevArr[0], slowPrev = slowPrevArr[0];
   
   bool recentCrossover = (fastPrev >= slowPrev && fastEMA[tf] < slowEMA[tf]);
   
   // Check EMA separation
   double separation = (slowEMA[tf] - fastEMA[tf]) / _Point;
   if(separation < MinEMASeparation / _Point)
      return false;
   
   // Layer 2: Keltner Channel Alignment
   if(UseKeltnerChannel)
   {
      double currentPrice = iClose(_Symbol, TF_Operational, 0);
      if(currentPrice >= keltnerMiddle[tf])
         return false;
      if(currentPrice <= keltnerLower[tf] * 1.02) // Too close to lower band
         return false;
   }
   
   // Layer 3: RSI Filter
   if(UseRSIFilter)
   {
      if(rsi[tf] <= RSI_Lower)
         return false;
      if(rsi[tf] > 60) // Too overbought, wait for rejection
         return false;
      
      // Check if RSI is falling
      double rsiPrevArr[1]; ArrayInitialize(rsiPrevArr,0.0);
      if(CopyBuffer(handleRSI[tf], 0, 1, 1, rsiPrevArr) <= 0) return false;
      if(rsi[tf] > rsiPrevArr[0] && rsi[tf] > 50) // Not falling from overbought
         return false;
   }
   
   // Layer 4: Volume Confirmation
   if(VolumeFilter)
   {
      double avgVolume = CalculateAverageVolume(tf, 20);
      if(volData[tf] < avgVolume * MinVolumeRatio)
         return false;
   }
   
   // Layer 5: Price Action
   if(!PriceActionConfirmsShort())
      return false;
   
   return true;
}

//+------------------------------------------------------------------+
//| Price action confirms LONG                                      |
//+------------------------------------------------------------------+
bool PriceActionConfirmsLong()
{
   // Check for higher highs and higher lows
   double high0 = iHigh(_Symbol, TF_Operational, 0);
   double high1 = iHigh(_Symbol, TF_Operational, 1);
   double low0 = iLow(_Symbol, TF_Operational, 0);
   double low1 = iLow(_Symbol, TF_Operational, 1);
   
   // Check for bullish patterns
   bool higherHigh = (high0 > high1);
   bool higherLow = (low0 > low1);
   
   // Check for bullish engulfing or hammer
   double open0 = iOpen(_Symbol, TF_Operational, 0);
   double close0 = iClose(_Symbol, TF_Operational, 0);
   double open1 = iOpen(_Symbol, TF_Operational, 1);
   double close1 = iClose(_Symbol, TF_Operational, 1);
   
   bool bullishCandle = (close0 > open0);
   bool bullishEngulfing = (close0 > open1 && open0 < close1 && close0 > close1 && open0 < open1);
   
   return (higherHigh || higherLow || bullishCandle || bullishEngulfing);
}

//+------------------------------------------------------------------+
//| Price action confirms SHORT                                     |
//+------------------------------------------------------------------+
bool PriceActionConfirmsShort()
{
   // Check for lower highs and lower lows
   double high0 = iHigh(_Symbol, TF_Operational, 0);
   double high1 = iHigh(_Symbol, TF_Operational, 1);
   double low0 = iLow(_Symbol, TF_Operational, 0);
   double low1 = iLow(_Symbol, TF_Operational, 1);
   
   bool lowerHigh = (high0 < high1);
   bool lowerLow = (low0 < low1);
   
   // Check for bearish patterns
   double open0 = iOpen(_Symbol, TF_Operational, 0);
   double close0 = iClose(_Symbol, TF_Operational, 0);
   double open1 = iOpen(_Symbol, TF_Operational, 1);
   double close1 = iClose(_Symbol, TF_Operational, 1);
   
   bool bearishCandle = (close0 < open0);
   bool bearishEngulfing = (close0 < open1 && open0 > close1 && close0 < close1 && open0 > open1);
   
   return (lowerHigh || lowerLow || bearishCandle || bearishEngulfing);
}

//+------------------------------------------------------------------+
//| Calculate average volume                                         |
//+------------------------------------------------------------------+
double CalculateAverageVolume(int tfIndex, int period)
{
   double volBuffer[];
   ArraySetAsSeries(volBuffer, true);
   if(CopyBuffer(handleVolume[tfIndex], 0, 0, period, volBuffer) <= 0)
      return 0;
   
   double sum = 0;
   for(int i = 0; i < period; i++)
   {
      sum += volBuffer[i];
   }
   
   return sum / period;
}

//+------------------------------------------------------------------+
//| Calculate position size                                          |
//+------------------------------------------------------------------+
double CalculatePositionSize(double stopLossPips)
{
   double riskAmount = account.Balance() * (BaseRiskPercent / 100.0);
   
   // Apply Kelly Criterion if enabled
   if(UseKellyCriterion)
   {
      double winRate = (totalTrades > 0) ? (double)winningTrades / totalTrades : 0.5;
      double avgWin = (winningTrades > 0) ? totalProfit / winningTrades : 1.0;
      double avgLoss = (totalTrades - winningTrades > 0) ? MathAbs(totalLoss) / (totalTrades - winningTrades) : 1.0;
      
      if(avgLoss > 0)
      {
         double kellyPercent = (winRate * avgWin - (1 - winRate) * avgLoss) / avgWin;
         kellyPercent = MathMax(0.01, MathMin(0.25, kellyPercent)); // Cap at 25%
         riskAmount = account.Balance() * kellyPercent;
      }
   }
   
   // Apply multipliers
   double trendMultiplier = GetTrendStrengthMultiplier();
   double separationMultiplier = GetEMASeparationMultiplier();
   double timeMultiplier = GetTimeOfDayMultiplier();
   double volatilityMultiplier = GetVolatilityMultiplier();
   double accountHeatMultiplier = GetAccountHeatMultiplier();
   
   riskAmount *= trendMultiplier * separationMultiplier * timeMultiplier * volatilityMultiplier * accountHeatMultiplier;
   
   // Apply reduction after losses
   if(ReduceAfterLoss && consecutiveLosses >= ConsecutiveLosses)
   {
      riskAmount *= ReductionFactor;
   }
   
   // Cap at maximum risk
   double maxRiskAmount = account.Balance() * (MaxRiskPerTrade / 100.0);
   riskAmount = MathMin(riskAmount, maxRiskAmount);
   
   // Calculate lot size
   double tickValue = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double tickSize = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   double pipValue = (tickValue / tickSize) * stopLossPips;
   
   if(pipValue <= 0) return 0;
   
   double lotSize = riskAmount / pipValue;
   
   // Normalize lot size
   double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double lotStep = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   
   lotSize = MathFloor(lotSize / lotStep) * lotStep;
   lotSize = MathMax(minLot, MathMin(maxLot, lotSize));
   
   return lotSize;
}

//+------------------------------------------------------------------+
//| Get trend strength multiplier                                    |
//+------------------------------------------------------------------+
double GetTrendStrengthMultiplier()
{
   ENUM_TREND_DIRECTION trend = AnalyzeMultiTimeframe();
   
   if(trend == TREND_STRONG_BULLISH || trend == TREND_STRONG_BEARISH)
      return 1.8;
   else if(trend == TREND_MODERATE_BULLISH || trend == TREND_MODERATE_BEARISH)
      return 1.2;
   else
      return 0.7;
}

//+------------------------------------------------------------------+
//| Get EMA separation multiplier                                    |
//+------------------------------------------------------------------+
double GetEMASeparationMultiplier()
{
   double separation = MathAbs(fastEMA[0] - slowEMA[0]);
   double atrValue = (UseATRStop && atr[0] > 0) ? atr[0] : separation * 2;
   
   double ratio = separation / atrValue;
   
   if(ratio > 1.5)
      return 1.3;
   else if(ratio > 1.0)
      return 1.1;
   else if(ratio > 0.5)
      return 1.0;
   else
      return 0.8;
}

//+------------------------------------------------------------------+
//| Get time of day multiplier                                       |
//+------------------------------------------------------------------+
double GetTimeOfDayMultiplier()
{
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   
   if(dt.hour >= BestTradingHourStart && dt.hour < BestTradingHourEnd)
      return 1.4; // London/NY overlap
   else if(dt.hour >= 0 && dt.hour < 7)
      return 0.6; // Asian session
   else
      return 1.0;
}

//+------------------------------------------------------------------+
//| Get volatility multiplier                                        |
//+------------------------------------------------------------------+
double GetVolatilityMultiplier()
{
   ENUM_VOLATILITY_REGIME regime = GetVolatilityRegime();
   
   switch(regime)
   {
      case VOL_VERY_LOW:
      case VOL_LOW:
         return 1.2;
      case VOL_NORMAL:
         return 1.0;
      case VOL_HIGH:
         return 0.8;
      case VOL_EXTREME:
         return 0.6;
      default:
         return 1.0;
   }
}

//+------------------------------------------------------------------+
//| Get account heat multiplier                                      |
//+------------------------------------------------------------------+
double GetAccountHeatMultiplier()
{
   double currentDrawdown = (peakBalance > 0) ? ((peakBalance - account.Balance()) / peakBalance * 100.0) : 0;
   
   if(currentDrawdown > 5.0)
      return 0.5;
   else if(currentDrawdown > 3.0)
      return 0.7;
   else if(currentDrawdown > 1.0)
      return 0.9;
   else
      return 1.0;
}

//+------------------------------------------------------------------+
//| Get volatility regime                                            |
//+------------------------------------------------------------------+
ENUM_VOLATILITY_REGIME GetVolatilityRegime()
{
   if(!UseATRStop || atr[0] <= 0)
      return VOL_NORMAL;
   
   // Calculate average ATR
   double atrBuffer[];
   ArraySetAsSeries(atrBuffer, true);
   if(CopyBuffer(handleATR[0], 0, 0, 50, atrBuffer) <= 0)
      return VOL_NORMAL;
   
   double avgATR = 0;
   for(int i = 0; i < 50; i++)
   {
      avgATR += atrBuffer[i];
   }
   avgATR /= 50;
   
   double ratio = atr[0] / avgATR;
   
   if(ratio < 0.3)
      return VOL_VERY_LOW;
   else if(ratio < 0.7)
      return VOL_LOW;
   else if(ratio < 1.3)
      return VOL_NORMAL;
   else if(ratio < 2.0)
      return VOL_HIGH;
   else
      return VOL_EXTREME;
}

//+------------------------------------------------------------------+
//| Calculate trend strength score (0-100)                           |
//+------------------------------------------------------------------+
double CalculateTrendStrength()
{
   // Component 1: EMA Separation (40% weight)
   double separation = MathAbs(fastEMA[0] - slowEMA[0]);
   double atrValue = (UseATRStop && atr[0] > 0) ? atr[0] : separation * 2;
   double separationScore = MathMin(100, (separation / atrValue) * 100 * 2);
   separationScore *= 0.4;
   
   // Component 2: ADX-like calculation (30% weight)
   // Simplified ADX using EMA slopes
   double fastSlope = 0, slowSlope = 0;
   double fastPrevArr[1], slowPrevArr[1];
   ArrayInitialize(fastPrevArr,0.0); ArrayInitialize(slowPrevArr,0.0);
   if(CopyBuffer(handleFastEMA[0], 0, 1, 1, fastPrevArr) > 0 &&
      CopyBuffer(handleSlowEMA[0], 0, 1, 1, slowPrevArr) > 0)
   {
      fastSlope = (fastEMA[0] - fastPrevArr[0]) / fastPrevArr[0] * 100;
      slowSlope = (slowEMA[0] - slowPrevArr[0]) / slowPrevArr[0] * 100;
   }
   
   double adxScore = MathMin(100, MathAbs(fastSlope - slowSlope) * 10);
   adxScore *= 0.3;
   
   // Component 3: Slope Correlation (20% weight)
   bool slopesAligned = ((fastSlope > 0 && slowSlope > 0) || (fastSlope < 0 && slowSlope < 0));
   double correlationScore = slopesAligned ? 100 : 0;
   if(slopesAligned)
   {
      double slopeRatio = MathAbs(fastSlope / (slowSlope != 0 ? slowSlope : 1));
      correlationScore = MathMin(100, slopeRatio * 50);
   }
   correlationScore *= 0.2;
   
   // Component 4: Time in Trend (10% weight)
   // Count consecutive bars with same trend
   int trendBars = 0;
   bool isUptrend = (fastEMA[0] > slowEMA[0]);
   for(int i = 1; i <= 20; i++)
   {
      double fastHistArr[1], slowHistArr[1];
      ArrayInitialize(fastHistArr,0.0); ArrayInitialize(slowHistArr,0.0);
      if(CopyBuffer(handleFastEMA[0], 0, i, 1, fastHistArr) > 0 &&
         CopyBuffer(handleSlowEMA[0], 0, i, 1, slowHistArr) > 0)
      {
         bool histTrend = (fastHistArr[0] > slowHistArr[0]);
         if(histTrend == isUptrend)
            trendBars++;
         else
            break;
      }
   }
   double timeScore = MathMin(100, (trendBars / 20.0) * 100);
   timeScore *= 0.1;
   
   double totalScore = separationScore + adxScore + correlationScore + timeScore;
   return MathMax(0, MathMin(100, totalScore));
}

//+------------------------------------------------------------------+
//| Open long position                                               |
//+------------------------------------------------------------------+
void OpenLongPosition(const SCrossoverDecision& entryDecision)
{
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double stopLoss = CalculateStopLoss(true);
   if(g_paramCalculator != NULL && entryDecision.AdaptiveParams.StopLossDistance > 0 && atr[0] > 0)
   {
      double adaptiveStop = entryDecision.AdaptiveParams.StopLossDistance * atr[0];
      stopLoss = ask - adaptiveStop;
   }
   double stopLossPips = MathAbs(ask - stopLoss) / _Point;
   
   if(stopLossPips <= 0) return;
   
   double lotSize = CalculatePositionSize(stopLossPips);
   if(lotSize <= 0) return;
   if(entryDecision.AdaptiveParams.PositionSizeMultiplier > 0)
      lotSize *= entryDecision.AdaptiveParams.PositionSizeMultiplier;
   
   // Calculate profit targets
   double risk = MathAbs(ask - stopLoss);
   double tp1 = ask + (risk * TP1_RR);
   double tp2 = ask + (risk * TP2_RR);
   double tp3 = ask + (risk * TP3_RR);
   double tpMultiplier = entryDecision.AdaptiveParams.TakeProfitDistance > 0 ? entryDecision.AdaptiveParams.TakeProfitDistance : TP4_RR;
   double tp4 = ask + (risk * tpMultiplier);
   
   // Normalize prices
   double tickSize = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   stopLoss = NormalizeDouble(stopLoss, _Digits);
   tp1 = NormalizeDouble(tp1, _Digits);
   tp2 = NormalizeDouble(tp2, _Digits);
   tp3 = NormalizeDouble(tp3, _Digits);
   tp4 = NormalizeDouble(tp4, _Digits);
   
   if(ScaleOutProfits && ScaleOutLevels >= 4)
   {
      // Open with multiple TPs using partial closes
      if(trade.Buy(lotSize, _Symbol, ask, stopLoss, tp4, "9/21 EMA Long"))
      {
         Print("Long position opened: Lots=", lotSize, " SL=", stopLoss, " TP=", tp4);
      }
   }
   else
   {
      // Single TP
      if(trade.Buy(lotSize, _Symbol, ask, stopLoss, tp3, "9/21 EMA Long"))
      {
         Print("Long position opened: Lots=", lotSize, " SL=", stopLoss, " TP=", tp3);
      }
   }
}

//+------------------------------------------------------------------+
//| Open short position                                              |
//+------------------------------------------------------------------+
void OpenShortPosition(const SCrossoverDecision& entryDecision)
{
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double stopLoss = CalculateStopLoss(false);
   if(g_paramCalculator != NULL && entryDecision.AdaptiveParams.StopLossDistance > 0 && atr[0] > 0)
   {
      double adaptiveStop = entryDecision.AdaptiveParams.StopLossDistance * atr[0];
      stopLoss = bid + adaptiveStop;
   }
   double stopLossPips = MathAbs(bid - stopLoss) / _Point;
   
   if(stopLossPips <= 0) return;
   
   double lotSize = CalculatePositionSize(stopLossPips);
   if(lotSize <= 0) return;
   if(entryDecision.AdaptiveParams.PositionSizeMultiplier > 0)
      lotSize *= entryDecision.AdaptiveParams.PositionSizeMultiplier;
   
   // Calculate profit targets
   double risk = MathAbs(bid - stopLoss);
   double tp1 = bid - (risk * TP1_RR);
   double tp2 = bid - (risk * TP2_RR);
   double tp3 = bid - (risk * TP3_RR);
   double tpMultiplier = entryDecision.AdaptiveParams.TakeProfitDistance > 0 ? entryDecision.AdaptiveParams.TakeProfitDistance : TP4_RR;
   double tp4 = bid - (risk * tpMultiplier);
   
   // Normalize prices
   stopLoss = NormalizeDouble(stopLoss, _Digits);
   tp1 = NormalizeDouble(tp1, _Digits);
   tp2 = NormalizeDouble(tp2, _Digits);
   tp3 = NormalizeDouble(tp3, _Digits);
   tp4 = NormalizeDouble(tp4, _Digits);
   
   if(ScaleOutProfits && ScaleOutLevels >= 4)
   {
      if(trade.Sell(lotSize, _Symbol, bid, stopLoss, tp4, "9/21 EMA Short"))
      {
         Print("Short position opened: Lots=", lotSize, " SL=", stopLoss, " TP=", tp4);
      }
   }
   else
   {
      if(trade.Sell(lotSize, _Symbol, bid, stopLoss, tp3, "9/21 EMA Short"))
      {
         Print("Short position opened: Lots=", lotSize, " SL=", stopLoss, " TP=", tp3);
      }
   }
}

//+------------------------------------------------------------------+
//| Calculate stop loss                                              |
//+------------------------------------------------------------------+
double CalculateStopLoss(bool isLong)
{
   double stopLoss = 0;
   
   if(UseATRStop && atr[0] > 0)
   {
      double currentPrice = (isLong) ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
      double atrStop = atr[0] * ATR_StopMultiplier;
      
      if(isLong)
         stopLoss = currentPrice - atrStop;
      else
         stopLoss = currentPrice + atrStop;
   }
   else
   {
      // Use EMA-based stop
      if(isLong)
         stopLoss = slowEMA[0] - (fastEMA[0] - slowEMA[0]) * 0.5;
      else
         stopLoss = slowEMA[0] + (slowEMA[0] - fastEMA[0]) * 0.5;
   }
   
   return NormalizeDouble(stopLoss, _Digits);
}

//+------------------------------------------------------------------+
//| Manage individual position (trailing, exits, pyramiding, etc.)   |
//+------------------------------------------------------------------+
void ManageIndividualPosition(ulong ticket)
{
   if(!position.SelectByTicket(ticket))
      return;
   
   // Check time-based exit
   if(TimeBasedExits)
   {
      datetime openTime = (datetime)position.Time();
      int barsSinceOpen = Bars(_Symbol, TF_Operational, openTime, TimeCurrent());
      if(barsSinceOpen >= MaxTradeDuration)
      {
         trade.PositionClose(ticket);
         Print("Position closed due to time limit: ", ticket);
         return;
      }
   }
   
   // Check for pyramiding opportunity
   if(AllowPyramiding)
   {
      CheckPyramidingOpportunity(ticket);
   }
   
   // Manage trailing stop
   if(UseTrailingStop)
   {
      ManageTrailingStop(ticket);
   }
   
   // Check for partial profit taking
   if(ScaleOutProfits)
   {
      CheckPartialProfitTaking(ticket);
   }
   
   // Check for exit signals
   CheckExitSignals(ticket);
}

//+------------------------------------------------------------------+
//| Manage trailing stop                                             |
//+------------------------------------------------------------------+
void ManageTrailingStop(ulong ticket)
{
   if(!position.SelectByTicket(ticket))
      return;
   
   double currentPrice = (position.PositionType() == POSITION_TYPE_BUY) ? 
                         SymbolInfoDouble(_Symbol, SYMBOL_BID) : 
                         SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   
   double openPrice = position.PriceOpen();
   double currentSL = position.StopLoss();
   double currentTP = position.TakeProfit();
   
   double risk = MathAbs(openPrice - currentSL);
   double profit = (position.PositionType() == POSITION_TYPE_BUY) ? 
                   (currentPrice - openPrice) : (openPrice - currentPrice);
   
   // Start trailing after reaching trail start level
   if(profit < risk * TrailStart)
      return;
   
   double newSL = 0;
   
   switch(TrailMethod)
   {
      case TRAIL_EMA:
         if(position.PositionType() == POSITION_TYPE_BUY)
            newSL = fastEMA[0] - (atr[0] * 0.5);
         else
            newSL = fastEMA[0] + (atr[0] * 0.5);
         break;
         
      case TRAIL_ATR:
         if(position.PositionType() == POSITION_TYPE_BUY)
            newSL = currentPrice - (atr[0] * ATR_StopMultiplier);
         else
            newSL = currentPrice + (atr[0] * ATR_StopMultiplier);
         break;
         
      case TRAIL_SWING:
         // Use recent swing low/high
         if(position.PositionType() == POSITION_TYPE_BUY)
         {
            double swingLow = iLow(_Symbol, TF_Operational, iLowest(_Symbol, TF_Operational, MODE_LOW, 10, 0));
            newSL = swingLow - (atr[0] * 0.3);
         }
         else
         {
            double swingHigh = iHigh(_Symbol, TF_Operational, iHighest(_Symbol, TF_Operational, MODE_HIGH, 10, 0));
            newSL = swingHigh + (atr[0] * 0.3);
         }
         break;
         
      case TRAIL_HYBRID:
         {
         // Combine EMA and ATR
         double emaSL = (position.PositionType() == POSITION_TYPE_BUY) ? 
                        (fastEMA[0] - atr[0] * 0.5) : 
                        (fastEMA[0] + atr[0] * 0.5);
         double atrSL = (position.PositionType() == POSITION_TYPE_BUY) ? 
                        (currentPrice - atr[0] * ATR_StopMultiplier) : 
                        (currentPrice + atr[0] * ATR_StopMultiplier);
         newSL = (position.PositionType() == POSITION_TYPE_BUY) ? 
                 MathMax(emaSL, atrSL) : MathMin(emaSL, atrSL);
         }
         break;
   }
   
   newSL = NormalizeDouble(newSL, _Digits);
   
   // Only move stop in favorable direction
   if(position.PositionType() == POSITION_TYPE_BUY)
   {
      if(newSL > currentSL && newSL < currentPrice)
      {
         trade.PositionModify(ticket, newSL, currentTP);
      }
   }
   else
   {
      if((newSL < currentSL || currentSL == 0) && newSL > currentPrice)
      {
         trade.PositionModify(ticket, newSL, currentTP);
      }
   }
}

//+------------------------------------------------------------------+
//| Check pyramiding opportunity                                     |
//+------------------------------------------------------------------+
void CheckPyramidingOpportunity(ulong ticket)
{
   if(!position.SelectByTicket(ticket))
      return;
   
   // Count existing positions in same direction
   int pyramidLevel = CountPyramidLevels(ticket);
   if(pyramidLevel >= MaxPyramidLevels)
      return;
   
   bool isLong = (position.PositionType() == POSITION_TYPE_BUY);
   double openPrice = position.PriceOpen();
   double currentSL = position.StopLoss();
   double currentPrice = (isLong) ? SymbolInfoDouble(_Symbol, SYMBOL_BID) : SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   
   double risk = MathAbs(openPrice - currentSL);
   double profit = (isLong) ? (currentPrice - openPrice) : (openPrice - currentPrice);
   
   // Check if original thesis is still valid
   if(isLong && fastEMA[0] <= slowEMA[0])
      return;
   if(!isLong && fastEMA[0] >= slowEMA[0])
      return;
   
   // Check if EMAs are still expanding (trend strengthening)
   double currentSeparation = MathAbs(fastEMA[0] - slowEMA[0]);
   double prevSeparation = 0;
   double fastPrevArr2[1], slowPrevArr2[1];
   ArrayInitialize(fastPrevArr2,0.0); ArrayInitialize(slowPrevArr2,0.0);
   if(CopyBuffer(handleFastEMA[0], 0, 1, 1, fastPrevArr2) > 0 && 
      CopyBuffer(handleSlowEMA[0], 0, 1, 1, slowPrevArr2) > 0)
   {
      prevSeparation = MathAbs(fastPrevArr2[0] - slowPrevArr2[0]);
   }
   
   bool emasExpanding = (currentSeparation > prevSeparation);
   
   // Pyramiding conditions:
   // Tier 1: Add at 1× risk profit (30% of initial size)
   // Tier 2: Add at 2× risk profit (20% of initial size)
   // Tier 3: Add at 3× risk profit (10% of initial size)
   
   double addLevel1 = risk * 1.0;
   double addLevel2 = risk * 2.0;
   double addLevel3 = risk * 3.0;
   
   double addSize = 0;
   bool shouldAdd = false;
   
   if(pyramidLevel == 0 && profit >= addLevel1 && emasExpanding)
   {
      addSize = position.Volume() * PyramidMultiplier * 0.6; // 30% of initial
      shouldAdd = true;
   }
   else if(pyramidLevel == 1 && profit >= addLevel2 && emasExpanding)
   {
      addSize = position.Volume() * PyramidMultiplier * 0.4; // 20% of initial
      shouldAdd = true;
   }
   else if(pyramidLevel == 2 && profit >= addLevel3 && emasExpanding)
   {
      addSize = position.Volume() * PyramidMultiplier * 0.2; // 10% of initial
      shouldAdd = true;
   }
   
   if(shouldAdd && addSize > 0)
   {
      // Check for momentum divergence (avoid adding if diverging)
      if(UseRSIFilter)
      {
         if(isLong && rsi[0] > 70)
            return; // Too overbought
         if(!isLong && rsi[0] < 30)
            return; // Too oversold
      }
      
      // Check if not at major resistance/support
      if(UseKeltnerChannel)
      {
         if(isLong && currentPrice >= keltnerUpper[0] * 0.95)
            return; // Too close to upper band
         if(!isLong && currentPrice <= keltnerLower[0] * 1.05)
            return; // Too close to lower band
      }
      
      // Normalize lot size
      double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
      double maxLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
      double lotStep = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
      
      addSize = MathFloor(addSize / lotStep) * lotStep;
      addSize = MathMax(minLot, MathMin(maxLot, addSize));
      
      if(addSize >= minLot)
      {
         double entryPrice = (isLong) ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
         double stopLoss = currentSL; // Use same stop loss as original
         double takeProfit = (isLong) ? (entryPrice + risk * TP4_RR) : (entryPrice - risk * TP4_RR);
         
         stopLoss = NormalizeDouble(stopLoss, _Digits);
         takeProfit = NormalizeDouble(takeProfit, _Digits);
         
         if(isLong)
         {
            if(trade.Buy(addSize, _Symbol, entryPrice, stopLoss, takeProfit, "9/21 EMA Pyramid Long"))
            {
               Print("Pyramid added (Level ", pyramidLevel + 1, "): Lots=", addSize, " Ticket=", ticket);
            }
         }
         else
         {
            if(trade.Sell(addSize, _Symbol, entryPrice, stopLoss, takeProfit, "9/21 EMA Pyramid Short"))
            {
               Print("Pyramid added (Level ", pyramidLevel + 1, "): Lots=", addSize, " Ticket=", ticket);
            }
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Count pyramid levels for a position                             |
//+------------------------------------------------------------------+
int CountPyramidLevels(ulong mainTicket)
{
   if(!position.SelectByTicket(mainTicket))
      return 0;
   
   datetime mainOpenTime = (datetime)position.Time();
   bool isLong = (position.PositionType() == POSITION_TYPE_BUY);
   int count = 0;
   
   // Count positions in same direction opened after main position
   for(int i = 0; i < PositionsTotal(); i++)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == mainTicket) continue;
      
      if(!position.SelectByTicket(ticket))
         continue;
      
      if(position.Symbol() != _Symbol)
         continue;
      
      if(position.Magic() != 999999)
         continue;
      
      if(position.PositionType() == (isLong ? POSITION_TYPE_BUY : POSITION_TYPE_SELL))
      {
         datetime openTime = (datetime)position.Time();
         if(openTime >= mainOpenTime)
         {
            count++;
         }
      }
   }
   
   return count;
}

//+------------------------------------------------------------------+
//| Check partial profit taking                                      |
//+------------------------------------------------------------------+
void CheckPartialProfitTaking(ulong ticket)
{
   if(!position.SelectByTicket(ticket))
      return;
   
   double openPrice = position.PriceOpen();
   double currentSL = position.StopLoss();
   double currentPrice = (position.PositionType() == POSITION_TYPE_BUY) ? 
                         SymbolInfoDouble(_Symbol, SYMBOL_BID) : 
                         SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   
   double risk = MathAbs(openPrice - currentSL);
   if(risk <= 0) return;
   
   double profit = (position.PositionType() == POSITION_TYPE_BUY) ? 
                   (currentPrice - openPrice) : (openPrice - currentPrice);
   
   double volume = position.Volume();
   double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double lotStep = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   
   // Calculate profit targets
   double tp1 = (position.PositionType() == POSITION_TYPE_BUY) ? 
                (openPrice + risk * TP1_RR) : 
                (openPrice - risk * TP1_RR);
   double tp2 = (position.PositionType() == POSITION_TYPE_BUY) ? 
                (openPrice + risk * TP2_RR) : 
                (openPrice - risk * TP2_RR);
   double tp3 = (position.PositionType() == POSITION_TYPE_BUY) ? 
                (openPrice + risk * TP3_RR) : 
                (openPrice - risk * TP3_RR);
   
   // Check which profit levels have been reached
   // TP1: Take 25% at 1:1 RR
   if(profit >= risk * TP1_RR * 0.95 && profit < risk * TP2_RR * 0.95)
   {
      double partialVolume = volume * 0.25;
      partialVolume = MathFloor(partialVolume / lotStep) * lotStep;
      partialVolume = MathMax(minLot, partialVolume);
      
      if(partialVolume < volume - minLot) // Ensure we don't close entire position
      {
         // Check position comment to see if we've already taken TP1
         string comment = position.Comment();
         if(StringFind(comment, "TP1") < 0)
         {
            if(trade.PositionClosePartial(ticket, partialVolume))
            {
               Print("Partial profit taken at TP1 (", TP1_RR, ":1 RR): ", ticket, " Volume: ", partialVolume);
               // Note: In MQL5, we can't modify comment directly, so we track via other means
            }
         }
      }
   }
   
   // TP2: Take 25% at 1.5:1 RR
   if(profit >= risk * TP2_RR * 0.95 && profit < risk * TP3_RR * 0.95)
   {
      double partialVolume = volume * 0.25;
      partialVolume = MathFloor(partialVolume / lotStep) * lotStep;
      partialVolume = MathMax(minLot, partialVolume);
      
      if(partialVolume < volume - minLot)
      {
         string comment = position.Comment();
         if(StringFind(comment, "TP2") < 0)
         {
            if(trade.PositionClosePartial(ticket, partialVolume))
            {
               Print("Partial profit taken at TP2 (", TP2_RR, ":1 RR): ", ticket, " Volume: ", partialVolume);
            }
         }
      }
   }
   
   // TP3: Take 25% at 2:1 RR
   if(profit >= risk * TP3_RR * 0.95)
   {
      double partialVolume = volume * 0.25;
      partialVolume = MathFloor(partialVolume / lotStep) * lotStep;
      partialVolume = MathMax(minLot, partialVolume);
      
      if(partialVolume < volume - minLot)
      {
         string comment = position.Comment();
         if(StringFind(comment, "TP3") < 0)
         {
            if(trade.PositionClosePartial(ticket, partialVolume))
            {
               Print("Partial profit taken at TP3 (", TP3_RR, ":1 RR): ", ticket, " Volume: ", partialVolume);
            }
         }
      }
   }
   
   // Additional exit: RSI overbought/oversold with profit
   if(UseRSIFilter)
   {
      if(position.PositionType() == POSITION_TYPE_BUY && rsi[0] > 70 && profit > risk * 0.5)
      {
         // Take 50% profit when RSI overbought
         double partialVolume = volume * 0.5;
         partialVolume = MathFloor(partialVolume / lotStep) * lotStep;
         partialVolume = MathMax(minLot, partialVolume);
         
         if(partialVolume < volume - minLot)
         {
            if(trade.PositionClosePartial(ticket, partialVolume))
            {
               Print("Partial profit taken: RSI overbought - ", ticket);
            }
         }
      }
      else if(position.PositionType() == POSITION_TYPE_SELL && rsi[0] < 30 && profit > risk * 0.5)
      {
         // Take 50% profit when RSI oversold
         double partialVolume = volume * 0.5;
         partialVolume = MathFloor(partialVolume / lotStep) * lotStep;
         partialVolume = MathMax(minLot, partialVolume);
         
         if(partialVolume < volume - minLot)
         {
            if(trade.PositionClosePartial(ticket, partialVolume))
            {
               Print("Partial profit taken: RSI oversold - ", ticket);
            }
         }
      }
   }
   
   // Friday afternoon: Reduce position size
   if(FridayCloseRule)
   {
      MqlDateTime dt;
      TimeToStruct(TimeCurrent(), dt);
      if(dt.day_of_week == 5 && dt.hour >= 17) // Friday 5 PM onwards
      {
         if(profit > risk * 0.3) // Only if in profit
         {
            double partialVolume = volume * 0.5; // Close 50% before weekend
            partialVolume = MathFloor(partialVolume / lotStep) * lotStep;
            partialVolume = MathMax(minLot, partialVolume);
            
            if(partialVolume < volume - minLot)
            {
               string comment = position.Comment();
               if(StringFind(comment, "FRIDAY") < 0)
               {
                  if(trade.PositionClosePartial(ticket, partialVolume))
                  {
                     Print("Partial profit taken: Friday close rule - ", ticket);
                  }
               }
            }
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Check exit signals                                               |
//+------------------------------------------------------------------+
void CheckExitSignals(ulong ticket)
{
   if(!position.SelectByTicket(ticket))
      return;
   
   bool isLong = (position.PositionType() == POSITION_TYPE_BUY);
   
   // Exit on opposite EMA crossover
   if(isLong && fastEMA[0] < slowEMA[0])
   {
      trade.PositionClose(ticket);
      Print("Position closed: Opposite EMA crossover - ", ticket);
      return;
   }
   
   if(!isLong && fastEMA[0] > slowEMA[0])
   {
      trade.PositionClose(ticket);
      Print("Position closed: Opposite EMA crossover - ", ticket);
      return;
   }
   
   // Exit on RSI divergence
   if(UseRSIFilter)
   {
      if(isLong && rsi[0] > 70)
      {
         // Check for divergence
         double rsiPrevArr[1]; ArrayInitialize(rsiPrevArr,0.0);
         if(CopyBuffer(handleRSI[0], 0, 1, 1, rsiPrevArr) > 0)
         {
            if(rsi[0] > rsiPrevArr[0])
            {
               double pricePrev = iClose(_Symbol, TF_Operational, 1);
               double priceCurrent = iClose(_Symbol, TF_Operational, 0);
               
               // Bearish divergence: RSI rising but price not
               if(rsi[0] > rsiPrevArr[0] && priceCurrent <= pricePrev)
               {
                  trade.PositionClose(ticket);
                  Print("Position closed: RSI divergence - ", ticket);
                  return;
               }
            }
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Check circuit breakers                                           |
//+------------------------------------------------------------------+
bool CheckCircuitBreakers()
{
   double currentBalance = account.Balance();
   double currentEquity = account.Equity();
   
   // Update peak balance
   if(currentBalance > peakBalance)
      peakBalance = currentBalance;
   
   // Check daily loss
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   static int lastDay = -1;
   
   if(lastDay != dt.day)
   {
      dailyProfit = 0;
      lastDay = dt.day;
   }
   
   double todayProfit = currentBalance - (peakBalance - dailyProfit);
   dailyProfit = todayProfit;
   
   if(dailyProfit < 0 && MathAbs(dailyProfit) / accountStartBalance * 100.0 > MaxDailyLoss)
   {
      Print("Circuit Breaker: Daily loss limit reached");
      CloseAllPositions("Daily Loss Limit");
      return false;
   }
   
   // Check weekly loss
   datetime currentWeek = iTime(_Symbol, PERIOD_W1, 0);
   if(currentWeek != weekStart)
   {
      weeklyProfit = 0;
      weekStart = currentWeek;
   }
   
   if(weeklyProfit < 0 && MathAbs(weeklyProfit) / accountStartBalance * 100.0 > MaxWeeklyLoss)
   {
      Print("Circuit Breaker: Weekly loss limit reached");
      CloseAllPositions("Weekly Loss Limit");
      return false;
   }
   
   // Check drawdown
   double drawdown = (peakBalance > 0) ? ((peakBalance - currentEquity) / peakBalance * 100.0) : 0;
   if(drawdown > maxDrawdown)
      maxDrawdown = drawdown;
   
   if(drawdown > MaxDrawdown)
   {
      Print("Circuit Breaker: Max drawdown reached: ", drawdown, "%");
      CloseAllPositions("Max Drawdown");
      return false;
   }
   
   return true;
}

//+------------------------------------------------------------------+
//| Check if best trading time                                       |
//+------------------------------------------------------------------+
bool IsBestTradingTime()
{
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   
   return (dt.hour >= BestTradingHourStart && dt.hour < BestTradingHourEnd);
}

//+------------------------------------------------------------------+
//| Check if Friday close time                                       |
//+------------------------------------------------------------------+
bool IsFridayCloseTime()
{
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   
   return (dt.day_of_week == 5 && dt.hour >= FridayCloseHour);
}

//+------------------------------------------------------------------+
//| Close all positions                                              |
//+------------------------------------------------------------------+
void CloseAllPositions(string reason)
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket <= 0) continue;
      
      if(!position.SelectByTicket(ticket))
         continue;
      
      if(position.Symbol() != _Symbol)
         continue;
      
      if(position.Magic() != 999999)
         continue;
      
      trade.PositionClose(ticket);
      Print("Position closed: ", reason, " - Ticket: ", ticket);
   }
}

//+------------------------------------------------------------------+
//| Count open positions                                             |
//+------------------------------------------------------------------+
int CountOpenPositions()
{
   int count = 0;
   for(int i = 0; i < PositionsTotal(); i++)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket <= 0) continue;
      
      if(!position.SelectByTicket(ticket))
         continue;
      
      if(position.Symbol() == _Symbol && position.Magic() == 999999)
         count++;
   }
   
   return count;
}

//+------------------------------------------------------------------+
//| Update performance tracking                                      |
//+------------------------------------------------------------------+
void UpdatePerformanceTracking()
{
   // This would be called on trade close events
   // For now, we track basic metrics
   double currentBalance = account.Balance();
   
   if(currentBalance > peakBalance)
      peakBalance = currentBalance;
   
   double drawdown = (peakBalance > 0) ? ((peakBalance - currentBalance) / peakBalance * 100.0) : 0;
   if(drawdown > maxDrawdown)
      maxDrawdown = drawdown;
}

//+------------------------------------------------------------------+
//| Trade transaction event                                           |
//+------------------------------------------------------------------+
void OnTradeTransaction(const MqlTradeTransaction& trans,
                       const MqlTradeRequest& request,
                       const MqlTradeResult& result)
{
   if(trans.type == TRADE_TRANSACTION_DEAL_ADD)
   {
      if(HistoryDealSelect(trans.deal))
      {
         long dealType = HistoryDealGetInteger(trans.deal, DEAL_TYPE);
         long dealEntry = HistoryDealGetInteger(trans.deal, DEAL_ENTRY);
         
         if(dealEntry == DEAL_ENTRY_OUT)
         {
            double profit = HistoryDealGetDouble(trans.deal, DEAL_PROFIT);
            
            totalTrades++;
            if(profit > 0)
            {
               winningTrades++;
               totalProfit += profit;
               consecutiveLosses = 0;
            }
            else
            {
               totalLoss += profit;
               consecutiveLosses++;
            }
         }
      }
   }
  }
//+------------------------------------------------------------------+

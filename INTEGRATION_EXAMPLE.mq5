//+------------------------------------------------------------------+
//|                                    INTEGRATION_EXAMPLE.mq5        |
//|                        Example: How to Integrate New Classes      |
//|                                              shashi ByteBAba LLp |
//+------------------------------------------------------------------+
#property copyright "shashi ByteBAba LLp"
#property link      "https://www.mql5.com"
#property version   "1.00"

// This is an EXAMPLE file showing how to integrate the new class system
// Copy relevant parts into your main EA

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

// Global handler
CEMACrossoverHandler* g_crossoverHandler = NULL;
CAdaptiveResponseManager* g_responseManager = NULL;
CPositionManagementMatrix* g_positionMatrix = NULL;
CAdaptiveParameterCalculator* g_paramCalculator = NULL;

// Indicator handles
int g_handleFastEMA = INVALID_HANDLE;
int g_handleSlowEMA = INVALID_HANDLE;
int g_handleRSI = INVALID_HANDLE;
int g_handleVolume = INVALID_HANDLE;
int g_handleATR = INVALID_HANDLE;
int g_handleMACD = INVALID_HANDLE;

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   // Initialize indicators
   g_handleFastEMA = iMA(_Symbol, PERIOD_M15, 9, 0, MODE_EMA, PRICE_CLOSE);
   g_handleSlowEMA = iMA(_Symbol, PERIOD_M15, 21, 0, MODE_EMA, PRICE_CLOSE);
   g_handleRSI = iRSI(_Symbol, PERIOD_M15, 14, PRICE_CLOSE);
   g_handleVolume = iVolumes(_Symbol, PERIOD_M15, VOLUME_TICK);
   g_handleATR = iATR(_Symbol, PERIOD_M15, 14);
   g_handleMACD = iMACD(_Symbol, PERIOD_M15, 12, 26, 9, PRICE_CLOSE);
   
   if(g_handleFastEMA == INVALID_HANDLE || g_handleSlowEMA == INVALID_HANDLE)
   {
      Print("Failed to create EMA indicators");
      return INIT_FAILED;
   }
   
   // Initialize main crossover handler
   g_crossoverHandler = new CEMACrossoverHandler();
   if(!g_crossoverHandler.Initialize(_Symbol, PERIOD_M15,
                                     g_handleFastEMA, g_handleSlowEMA,
                                     g_handleRSI, g_handleVolume, g_handleATR,
                                     g_handleMACD, PERIOD_H1))
   {
      Print("Failed to initialize Crossover Handler");
      return INIT_FAILED;
   }
   
   // Initialize response manager
   CEMATouchClassifier* touchClassifier = NULL; // Would get from handler
   CPullbackRecoveryAnalyzer* recoveryAnalyzer = NULL; // Would get from handler
   g_responseManager = new CAdaptiveResponseManager();
   // Note: In full implementation, you'd get these from the handler
   // For now, this is a placeholder showing the structure
   
   // Initialize position matrix
   g_positionMatrix = new CPositionManagementMatrix();
   if(!g_positionMatrix.Initialize(_Symbol, PERIOD_M15, &trade, &position, recoveryAnalyzer))
   {
      Print("Failed to initialize Position Matrix");
      return INIT_FAILED;
   }
   
   // Initialize parameter calculator
   g_paramCalculator = new CAdaptiveParameterCalculator();
   if(!g_paramCalculator.Initialize(_Symbol, PERIOD_M15, g_handleATR, recoveryAnalyzer))
   {
      Print("Failed to initialize Parameter Calculator");
      return INIT_FAILED;
   }
   
   // Link components
   g_crossoverHandler.SetResponseManager(g_responseManager);
   g_crossoverHandler.SetPositionMatrix(g_positionMatrix);
   g_crossoverHandler.SetParameterCalculator(g_paramCalculator);
   
   Print("EMA Crossover Handler initialized successfully");
   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   // Release indicator handles
   if(g_handleFastEMA != INVALID_HANDLE) IndicatorRelease(g_handleFastEMA);
   if(g_handleSlowEMA != INVALID_HANDLE) IndicatorRelease(g_handleSlowEMA);
   if(g_handleRSI != INVALID_HANDLE) IndicatorRelease(g_handleRSI);
   if(g_handleVolume != INVALID_HANDLE) IndicatorRelease(g_handleVolume);
   if(g_handleATR != INVALID_HANDLE) IndicatorRelease(g_handleATR);
   if(g_handleMACD != INVALID_HANDLE) IndicatorRelease(g_handleMACD);
   
   // Delete class instances
   if(g_crossoverHandler != NULL) delete g_crossoverHandler;
   if(g_responseManager != NULL) delete g_responseManager;
   if(g_positionMatrix != NULL) delete g_positionMatrix;
   if(g_paramCalculator != NULL) delete g_paramCalculator;
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
   // Check for new bar
   static datetime lastBarTime = 0;
   datetime currentBarTime = iTime(_Symbol, PERIOD_M15, 0);
   bool isNewBar = (currentBarTime != lastBarTime);
   
   if(isNewBar)
   {
      lastBarTime = currentBarTime;
      
      // Process existing positions
      for(int i = PositionsTotal() - 1; i >= 0; i--)
      {
         ulong ticket = PositionGetTicket(i);
         if(ticket <= 0) continue;
         
         if(!position.SelectByTicket(ticket))
            continue;
         
         if(position.Symbol() != _Symbol)
            continue;
         
         // Process EMA touch/crossover for this position
         SCrossoverDecision decision = g_crossoverHandler.ProcessEMATouch(ticket);
         
         // Execute decision
         if(decision.ShouldAdd)
         {
            // Add to position based on decision
            double addSize = position.Volume() * (decision.ResponseAction.AddSizePercent / 100.0);
            // ... calculate entry price, stop loss, take profit
            // trade.PositionOpen(...);
         }
         
         if(decision.ShouldReduce)
         {
            // Reduce position
            g_crossoverHandler.ExecuteDecision(ticket, decision);
         }
         
         if(decision.ShouldExit)
         {
            // Close position
            trade.PositionClose(ticket);
         }
      }
      
      // Check for new entry signals
      SCrossoverDecision newDecision = g_crossoverHandler.ProcessEMACrossover();
      
      if(newDecision.ShouldEnter && newDecision.ConfidenceScore > 70)
      {
         // Open new position
         // Calculate position size, stop loss, take profit from decision.AdaptiveParams
         // trade.PositionOpen(...);
      }
   }
}

//+------------------------------------------------------------------+
//| Example: Process EMA Touch Event                                 |
//+------------------------------------------------------------------+
void ProcessEMATouchExample(ulong ticket)
{
   // Get decision from handler
   SCrossoverDecision decision = g_crossoverHandler.ProcessEMATouch(ticket);
   
   // Analyze decision
   Print("Touch Type: ", EnumToString(decision.TouchType));
   Print("Recovery Scenario: ", EnumToString(decision.RecoveryScenario));
   Print("Confidence: ", decision.ConfidenceScore);
   Print("Should Add: ", decision.ShouldAdd);
   Print("Should Reduce: ", decision.ShouldReduce);
   
   // Execute based on decision
   if(decision.ShouldAdd && decision.ConfidenceScore > 80)
   {
      // High confidence - add aggressively
      double addSize = position.Volume() * (decision.ResponseAction.AddSizePercent / 100.0);
      // ... open additional position
   }
   else if(decision.ShouldReduce)
   {
      // Reduce exposure
      g_crossoverHandler.ExecuteDecision(ticket, decision);
   }
}

//+------------------------------------------------------------------+
//| Example: Check for Healthy Pullback                              |
//+------------------------------------------------------------------+
bool CheckForHealthyPullback()
{
   // Determine current trend
   double fastEMA[], slowEMA[];
   ArraySetAsSeries(fastEMA, true);
   ArraySetAsSeries(slowEMA, true);
   
   if(CopyBuffer(g_handleFastEMA, 0, 0, 1, fastEMA) <= 0) return false;
   if(CopyBuffer(g_handleSlowEMA, 0, 0, 1, slowEMA) <= 0) return false;
   
   ENUM_DIRECTION trend = (fastEMA[0] > slowEMA[0]) ? DIRECTION_BULLISH : DIRECTION_BEARISH;
   
   // Check if it's a healthy pullback
   return g_crossoverHandler.IsHealthyPullback(trend);
}

//+------------------------------------------------------------------+
//| Example: Get Crossover Confidence                                |
//+------------------------------------------------------------------+
double GetCrossoverConfidenceExample()
{
   double fastEMA[], slowEMA[];
   ArraySetAsSeries(fastEMA, true);
   ArraySetAsSeries(slowEMA, true);
   
   if(CopyBuffer(g_handleFastEMA, 0, 0, 1, fastEMA) <= 0) return 0;
   if(CopyBuffer(g_handleSlowEMA, 0, 0, 1, slowEMA) <= 0) return 0;
   
   ENUM_DIRECTION trend = (fastEMA[0] > slowEMA[0]) ? DIRECTION_BULLISH : DIRECTION_BEARISH;
   
   return g_crossoverHandler.GetCrossoverConfidence(trend);
}
//+------------------------------------------------------------------+


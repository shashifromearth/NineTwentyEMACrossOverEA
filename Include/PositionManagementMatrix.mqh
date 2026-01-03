//+------------------------------------------------------------------+
//|                                  PositionManagementMatrix.mqh     |
//|                        Position Management Matrix                |
//|                                              shashi ByteBAba LLp |
//+------------------------------------------------------------------+
#property copyright "shashi ByteBAba LLp"
#property link      "https://www.mql5.com"
#property version   "1.00"

#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>
#include "PullbackRecoveryAnalyzer.mqh"
#include "AdaptiveResponseManager.mqh"

// ENUM_RECOVERY_SCENARIO is defined in AdaptiveResponseManager.mqh

//+------------------------------------------------------------------+
//| Position Adjustment Structure                                    |
//+------------------------------------------------------------------+
struct SPositionAdjustment
{
   double            AddSizePercent;      // 0-100
   double            CloseSizePercent;    // 0-100
   double            NewStopLoss;         // New stop loss price
   double            NewTakeProfit;       // New take profit price
   bool              MoveToBreakeven;      // Move stop to breakeven
   bool              ExtendTargets;        // Extend profit targets
   double            TargetExtensionFactor; // Factor to extend targets
   int               ConfidenceLevel;      // 0-100
   string            Reason;                // Reason for adjustment
};

//+------------------------------------------------------------------+
//| PositionManagementMatrix Class                                  |
//+------------------------------------------------------------------+
class CPositionManagementMatrix
{
private:
   string            m_symbol;
   ENUM_TIMEFRAMES   m_timeframe;
   CTrade*           m_trade;
   CPositionInfo*    m_position;
   CPullbackRecoveryAnalyzer* m_recoveryAnalyzer;
   
   // Helper methods
   SPositionAdjustment AdjustForStrongVRecovery(ulong ticket, const SPullbackRecovery &recovery);
   SPositionAdjustment AdjustForSlowURecovery(ulong ticket, const SPullbackRecovery &recovery);
   SPositionAdjustment AdjustForChoppyRecovery(ulong ticket, const SPullbackRecovery &recovery);
   SPositionAdjustment AdjustForFailedRecovery(ulong ticket, const SPullbackRecovery &recovery);
   SPositionAdjustment AdjustForReversal(ulong ticket, const SPullbackRecovery &recovery);
   double            CalculateAddSize(ulong ticket, double percent);
   double            CalculateCloseSize(ulong ticket, double percent);
   
public:
                     CPositionManagementMatrix();
                    ~CPositionManagementMatrix();
   
   bool              Initialize(string symbol, ENUM_TIMEFRAMES tf,
                                CTrade* trade, CPositionInfo* position,
                                CPullbackRecoveryAnalyzer* recoveryAnalyzer);
   
   SPositionAdjustment GetPositionAdjustment(ulong ticket, ENUM_RECOVERY_SCENARIO scenario, const SPullbackRecovery &recovery);
   bool              ExecuteAdjustment(ulong ticket, const SPositionAdjustment &adjustment);
   void              AdjustPositionBasedOnRecovery(ulong ticket, ENUM_RECOVERY_SCENARIO scenario, const SPullbackRecovery &recovery);
};

//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
CPositionManagementMatrix::CPositionManagementMatrix()
{
   m_symbol = "";
   m_timeframe = PERIOD_CURRENT;
   m_trade = NULL;
   m_position = NULL;
   m_recoveryAnalyzer = NULL;
}

//+------------------------------------------------------------------+
//| Destructor                                                       |
//+------------------------------------------------------------------+
CPositionManagementMatrix::~CPositionManagementMatrix()
{
   // Pointers managed externally
}

//+------------------------------------------------------------------+
//| Initialize                                                       |
//+------------------------------------------------------------------+
bool CPositionManagementMatrix::Initialize(string symbol, ENUM_TIMEFRAMES tf,
                                          CTrade* tradePtr, CPositionInfo* positionPtr,
                                          CPullbackRecoveryAnalyzer* recoveryAnalyzer)
{
   m_symbol = symbol;
   m_timeframe = tf;
   m_trade = tradePtr;
   m_position = positionPtr;
   m_recoveryAnalyzer = recoveryAnalyzer;
   
   return (m_trade != NULL && m_position != NULL && m_recoveryAnalyzer != NULL);
}

//+------------------------------------------------------------------+
//| Get Position Adjustment                                             |
//+------------------------------------------------------------------+
SPositionAdjustment CPositionManagementMatrix::GetPositionAdjustment(ulong ticket, ENUM_RECOVERY_SCENARIO scenario, const SPullbackRecovery &recovery)
{
   SPositionAdjustment adjustment;
   ZeroMemory(adjustment);
   
   if(!m_position.SelectByTicket(ticket))
      return adjustment;
   
   switch(scenario)
   {
      case RECOVERY_STRONG_V:
         adjustment = AdjustForStrongVRecovery(ticket, recovery);
         break;
      case RECOVERY_SLOW_U:
         adjustment = AdjustForSlowURecovery(ticket, recovery);
         break;
      case RECOVERY_CHOPPY:
         adjustment = AdjustForChoppyRecovery(ticket, recovery);
         break;
      case RECOVERY_FAILED:
         adjustment = AdjustForFailedRecovery(ticket, recovery);
         break;
      case RECOVERY_REVERSAL:
         adjustment = AdjustForReversal(ticket, recovery);
         break;
   }
   
   return adjustment;
}

//+------------------------------------------------------------------+
//| Execute Adjustment                                               |
//+------------------------------------------------------------------+
bool CPositionManagementMatrix::ExecuteAdjustment(ulong ticket, const SPositionAdjustment &adjustment)
{
   if(!m_position.SelectByTicket(ticket))
      return false;
   
   // Close partial position if needed
   if(adjustment.CloseSizePercent > 0)
   {
      double closeSize = CalculateCloseSize(ticket, adjustment.CloseSizePercent);
      if(closeSize > 0)
      {
         if(!m_trade.PositionClosePartial(ticket, closeSize))
         {
            Print("Failed to close partial position: ", GetLastError());
            return false;
         }
         Print("Closed ", adjustment.CloseSizePercent, "% of position: ", ticket);
      }
   }
   
   // Modify stop loss and take profit
   if(adjustment.NewStopLoss > 0 || adjustment.NewTakeProfit > 0 || adjustment.MoveToBreakeven)
   {
      double newSL = adjustment.NewStopLoss;
      double newTP = adjustment.NewTakeProfit;
      
      if(adjustment.MoveToBreakeven)
      {
         newSL = m_position.PriceOpen();
         double spread = SymbolInfoInteger(m_symbol, SYMBOL_SPREAD) * SymbolInfoDouble(m_symbol, SYMBOL_POINT);
         if(m_position.PositionType() == POSITION_TYPE_BUY)
            newSL -= spread;
         else
            newSL += spread;
      }
      
      if(newTP == 0)
         newTP = m_position.TakeProfit();
      if(newSL == 0)
         newSL = m_position.StopLoss();
      
      // Extend targets if needed
      if(adjustment.ExtendTargets && adjustment.TargetExtensionFactor > 1.0)
      {
         double openPrice = m_position.PriceOpen();
         double currentTP = m_position.TakeProfit();
         
         if(currentTP > 0)
         {
            double distance = MathAbs(currentTP - openPrice);
            if(m_position.PositionType() == POSITION_TYPE_BUY)
               newTP = openPrice + (distance * adjustment.TargetExtensionFactor);
            else
               newTP = openPrice - (distance * adjustment.TargetExtensionFactor);
         }
      }
      
      newSL = NormalizeDouble(newSL, _Digits);
      newTP = NormalizeDouble(newTP, _Digits);
      
      if(!m_trade.PositionModify(ticket, newSL, newTP))
      {
         Print("Failed to modify position: ", GetLastError());
         return false;
      }
      Print("Modified position: SL=", newSL, " TP=", newTP, " Ticket: ", ticket);
   }
   
   return true;
}

//+------------------------------------------------------------------+
//| Adjust Position Based On Recovery                                |
//+------------------------------------------------------------------+
void CPositionManagementMatrix::AdjustPositionBasedOnRecovery(ulong ticket, ENUM_RECOVERY_SCENARIO scenario, const SPullbackRecovery &recovery)
{
   SPositionAdjustment adjustment = GetPositionAdjustment(ticket, scenario, recovery);
   ExecuteAdjustment(ticket, adjustment);
}

//+------------------------------------------------------------------+
//| Adjust For Strong V Recovery                                     |
//+------------------------------------------------------------------+
SPositionAdjustment CPositionManagementMatrix::AdjustForStrongVRecovery(ulong ticket, const SPullbackRecovery &recovery)
{
   SPositionAdjustment adjustment;
   ZeroMemory(adjustment);
   
   // ADD TO POSITION
   adjustment.AddSizePercent = 50.0; // Add 50-70% of original
   adjustment.MoveToBreakeven = true;
   adjustment.ExtendTargets = true;
   adjustment.TargetExtensionFactor = 1.5; // Extend by 50%
   adjustment.ConfidenceLevel = 90;
   adjustment.Reason = "Strong V-shaped recovery - High conviction";
   
   return adjustment;
}

//+------------------------------------------------------------------+
//| Adjust For Slow U Recovery                                       |
//+------------------------------------------------------------------+
SPositionAdjustment CPositionManagementMatrix::AdjustForSlowURecovery(ulong ticket, const SPullbackRecovery &recovery)
{
   SPositionAdjustment adjustment;
   ZeroMemory(adjustment);
   
   // HOLD POSITION
   adjustment.AddSizePercent = 0;
   adjustment.CloseSizePercent = 0;
   adjustment.ConfidenceLevel = 60;
   adjustment.Reason = "Slow U-shaped recovery - Hold position";
   
   return adjustment;
}

//+------------------------------------------------------------------+
//| Adjust For Choppy Recovery                                       |
//+------------------------------------------------------------------+
SPositionAdjustment CPositionManagementMatrix::AdjustForChoppyRecovery(ulong ticket, const SPullbackRecovery &recovery)
{
   SPositionAdjustment adjustment;
   ZeroMemory(adjustment);
   
   if(!m_position.SelectByTicket(ticket))
      return adjustment;
   
   double profit = m_position.Profit();
   double volLocal = m_position.Volume();
   
   // REDUCE POSITION
   adjustment.CloseSizePercent = 50.0; // Close 50%
   
   // Tighten stop
   double currentSL = m_position.StopLoss();
   double openPrice = m_position.PriceOpen();
   double atrVal[];
   ArraySetAsSeries(atrVal, true);
   int atrHandle = iATR(m_symbol, m_timeframe, 14);
   if(CopyBuffer(atrHandle, 0, 0, 1, atrVal) > 0 && atrVal[0] > 0)
   {
   if(m_position.PositionType() == POSITION_TYPE_BUY)
         adjustment.NewStopLoss = openPrice - (atrVal[0] * 0.5);
      else
         adjustment.NewStopLoss = openPrice + (atrVal[0] * 0.5);
   }
   
   // Reduce targets
   adjustment.ExtendTargets = true;
   adjustment.TargetExtensionFactor = 0.7; // Reduce by 30%
   adjustment.ConfidenceLevel = 30;
   adjustment.Reason = "Choppy recovery - Reduce exposure";
   
   IndicatorRelease(atrHandle);
   
   return adjustment;
}

//+------------------------------------------------------------------+
//| Adjust For Failed Recovery                                       |
//+------------------------------------------------------------------+
SPositionAdjustment CPositionManagementMatrix::AdjustForFailedRecovery(ulong ticket, const SPullbackRecovery &recovery)
{
   SPositionAdjustment adjustment;
   ZeroMemory(adjustment);
   
   if(!m_position.SelectByTicket(ticket))
      return adjustment;
   
   // PREPARE EXIT
   adjustment.CloseSizePercent = 75.0; // Close 75% immediately
   
   // Very tight stop
   double currentPrice = (m_position.PositionType() == POSITION_TYPE_BUY) ?
                        SymbolInfoDouble(m_symbol, SYMBOL_BID) :
                        SymbolInfoDouble(m_symbol, SYMBOL_ASK);
   
   double atrVal2[];
   ArraySetAsSeries(atrVal2, true);
   int atrHandle = iATR(m_symbol, m_timeframe, 14);
   if(CopyBuffer(atrHandle, 0, 0, 1, atrVal2) > 0 && atrVal2[0] > 0)
   {
   if(m_position.PositionType() == POSITION_TYPE_BUY)
         adjustment.NewStopLoss = currentPrice - (atrVal2[0] * 0.3);
      else
         adjustment.NewStopLoss = currentPrice + (atrVal2[0] * 0.3);
   }
   
   adjustment.ConfidenceLevel = 10;
   adjustment.Reason = "Failed recovery - Prepare exit";
   
   IndicatorRelease(atrHandle);
   
   return adjustment;
}

//+------------------------------------------------------------------+
//| Adjust For Reversal                                              |
//+------------------------------------------------------------------+
SPositionAdjustment CPositionManagementMatrix::AdjustForReversal(ulong ticket, const SPullbackRecovery &recovery)
{
   SPositionAdjustment adjustment;
   ZeroMemory(adjustment);
   
   // REVERSE POSITION
   adjustment.CloseSizePercent = 100.0; // Close all
   adjustment.ConfidenceLevel = 20;
   adjustment.Reason = "Reversal confirmed - Close position";
   
   // Note: Opening reverse position would be handled by main EA
   
   return adjustment;
}

//+------------------------------------------------------------------+
//| Calculate Add Size                                               |
//+------------------------------------------------------------------+
double CPositionManagementMatrix::CalculateAddSize(ulong ticket, double percent)
{
   if(!m_position.SelectByTicket(ticket))
      return 0;
   
   double currentVolume = m_position.Volume();
   double addSize = currentVolume * (percent / 100.0);
   
   // Normalize
   double minLot = SymbolInfoDouble(m_symbol, SYMBOL_VOLUME_MIN);
   double maxLot = SymbolInfoDouble(m_symbol, SYMBOL_VOLUME_MAX);
   double lotStep = SymbolInfoDouble(m_symbol, SYMBOL_VOLUME_STEP);
   
   addSize = MathFloor(addSize / lotStep) * lotStep;
   addSize = MathMax(minLot, MathMin(maxLot, addSize));
   
   return addSize;
}

//+------------------------------------------------------------------+
//| Calculate Close Size                                              |
//+------------------------------------------------------------------+
double CPositionManagementMatrix::CalculateCloseSize(ulong ticket, double percent)
{
   if(!m_position.SelectByTicket(ticket))
      return 0;
   
   double currentVolume = m_position.Volume();
   double closeSize = currentVolume * (percent / 100.0);
   
   // Normalize
   double minLot = SymbolInfoDouble(m_symbol, SYMBOL_VOLUME_MIN);
   double lotStep = SymbolInfoDouble(m_symbol, SYMBOL_VOLUME_STEP);
   
   closeSize = MathFloor(closeSize / lotStep) * lotStep;
   closeSize = MathMax(minLot, closeSize);
   
   // Don't close entire position (leave at least min lot)
   if(closeSize >= currentVolume - minLot)
      closeSize = currentVolume - minLot;
   
   return closeSize;
}
//+------------------------------------------------------------------+


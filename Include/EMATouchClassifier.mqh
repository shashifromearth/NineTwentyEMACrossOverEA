//+------------------------------------------------------------------+
//|                                          EMATouchClassifier.mqh  |
//|                        EMA Touch/Bounce Detection Engine          |
//|                                              shashi ByteBAba LLp |
//+------------------------------------------------------------------+
#property copyright "shashi ByteBAba LLp"
#property link      "https://www.mql5.com"
#property version   "1.00"

#include <Trade\Trade.mqh>

//+------------------------------------------------------------------+
//| EMA Touch Type Enumeration                                       |
//+------------------------------------------------------------------+
enum ENUM_EMA_TOUCH_TYPE
{
   TOUCH_HEALTHY_SUPPORT,    // Touch with bounce, trend continues
   TOUCH_WEAK_SUPPORT,        // Touch with hesitation, possible break
   TOUCH_BREAK_THROUGH,       // Closes through EMA, reversal likely
   TOUCH_CHOP_ZONE,           // Multiple touches, no direction
   TOUCH_FALSE_BREAKOUT       // Breaks then quickly reverses
};

//+------------------------------------------------------------------+
//| Direction Enumeration                                            |
//+------------------------------------------------------------------+
enum ENUM_DIRECTION
{
   DIRECTION_BULLISH,
   DIRECTION_BEARISH,
   DIRECTION_NEUTRAL
};

//+------------------------------------------------------------------+
//| Touch Analysis Result Structure                                  |
//+------------------------------------------------------------------+
struct STouchAnalysis
{
   ENUM_EMA_TOUCH_TYPE   TouchType;
   double                TouchDistance;      // Distance from EMA at touch
   double                BounceStrength;     // 0-100 score
   bool                  IsValidBounce;       // True if bounce confirmed
   int                   TouchCount;         // Number of touches in recent bars
   double                VolumeRatio;        // Volume at touch vs average
   double                RSIScore;           // RSI position at touch
   bool                  HigherTFAligned;    // Higher timeframe alignment
   double                ConfidenceScore;    // Overall confidence 0-100
};

//+------------------------------------------------------------------+
//| EMATouchClassifier Class                                        |
//+------------------------------------------------------------------+
class CEMATouchClassifier
{
private:
   string            m_symbol;
   ENUM_TIMEFRAMES   m_timeframe;
   int               m_fastEMAHandle;
   int               m_slowEMAHandle;
   int               m_rsiHandle;
   int               m_volumeHandle;
   int               m_atrHandle;
   int               m_higherTF;
   
   // Helper methods
   bool              AnalyzeCandlePattern(int shift, ENUM_DIRECTION trend);
   double            CalculateVolumeRatio(int shift);
   double            GetRSIAtTouch(int shift);
   bool              CheckHigherTFAlignment(ENUM_DIRECTION trend);
   int               CountRecentTouches(int bars, double fastEMAVal, double slowEMAVal);
   double            CalculateBounceStrength(int shift, ENUM_DIRECTION trend);
   
public:
                     CEMATouchClassifier();
                    ~CEMATouchClassifier();
   
   bool              Initialize(string symbol, ENUM_TIMEFRAMES tf, 
                                int fastEMAHandle, int slowEMAHandle,
                                int rsiHandle, int volumeHandle, int atrHandle,
                                ENUM_TIMEFRAMES higherTF);
   
   STouchAnalysis    ClassifyEMATouch(ENUM_DIRECTION trend, int emaType = 0); // 0=9EMA, 1=21EMA
   ENUM_EMA_TOUCH_TYPE GetTouchType(ENUM_DIRECTION trend, int emaType = 0);
   double            GetTouchConfidence(ENUM_DIRECTION trend, int emaType = 0);
   bool              IsHealthyPullback(ENUM_DIRECTION trend);
   bool              IsFailedBreakout(ENUM_DIRECTION trend);
   bool              IsChopZone();
};

//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
CEMATouchClassifier::CEMATouchClassifier()
{
   m_symbol = "";
   m_timeframe = PERIOD_CURRENT;
   m_fastEMAHandle = INVALID_HANDLE;
   m_slowEMAHandle = INVALID_HANDLE;
   m_rsiHandle = INVALID_HANDLE;
   m_volumeHandle = INVALID_HANDLE;
   m_atrHandle = INVALID_HANDLE;
   m_higherTF = PERIOD_CURRENT;
}

//+------------------------------------------------------------------+
//| Destructor                                                       |
//+------------------------------------------------------------------+
CEMATouchClassifier::~CEMATouchClassifier()
{
   // Handles are managed externally
}

//+------------------------------------------------------------------+
//| Initialize                                                       |
//+------------------------------------------------------------------+
bool CEMATouchClassifier::Initialize(string symbol, ENUM_TIMEFRAMES tf,
                                     int fastEMAHandle, int slowEMAHandle,
                                     int rsiHandle, int volumeHandle, int atrHandle,
                                     ENUM_TIMEFRAMES higherTF)
{
   m_symbol = symbol;
   m_timeframe = tf;
   m_fastEMAHandle = fastEMAHandle;
   m_slowEMAHandle = slowEMAHandle;
   m_rsiHandle = rsiHandle;
   m_volumeHandle = volumeHandle;
   m_atrHandle = atrHandle;
   m_higherTF = higherTF;
   
   return (m_fastEMAHandle != INVALID_HANDLE && m_slowEMAHandle != INVALID_HANDLE);
}

//+------------------------------------------------------------------+
//| Classify EMA Touch                                              |
//+------------------------------------------------------------------+
STouchAnalysis CEMATouchClassifier::ClassifyEMATouch(ENUM_DIRECTION trend, int emaType = 0)
{
   STouchAnalysis analysis;
   ZeroMemory(analysis);
   
   // Get EMA values
   double localFastEMA[], localSlowEMA[];
   ArraySetAsSeries(localFastEMA, true);
   ArraySetAsSeries(localSlowEMA, true);
   
   if(CopyBuffer(m_fastEMAHandle, 0, 0, 5, localFastEMA) <= 0) return analysis;
   if(CopyBuffer(m_slowEMAHandle, 0, 0, 5, localSlowEMA) <= 0) return analysis;
   
   double targetEMA = (emaType == 0) ? localFastEMA[0] : localSlowEMA[0];
   
   // Get current price data
   double open[], high[], low[], close[];
   ArraySetAsSeries(open, true);
   ArraySetAsSeries(high, true);
   ArraySetAsSeries(low, true);
   ArraySetAsSeries(close, true);
   
   if(CopyOpen(m_symbol, m_timeframe, 0, 5, open) <= 0) return analysis;
   if(CopyHigh(m_symbol, m_timeframe, 0, 5, high) <= 0) return analysis;
   if(CopyLow(m_symbol, m_timeframe, 0, 5, low) <= 0) return analysis;
   if(CopyClose(m_symbol, m_timeframe, 0, 5, close) <= 0) return analysis;
   
   // Calculate touch distance
   double touchDistance = 0;
   if(trend == DIRECTION_BULLISH)
      touchDistance = MathAbs(low[0] - targetEMA);
   else
      touchDistance = MathAbs(high[0] - targetEMA);
   
   analysis.TouchDistance = touchDistance;
   
   // Count recent touches
   analysis.TouchCount = CountRecentTouches(10, localFastEMA[0], localSlowEMA[0]);
   
   // Analyze candle pattern
   bool reversalPattern = AnalyzeCandlePattern(0, trend);
   
   // Volume analysis
   analysis.VolumeRatio = CalculateVolumeRatio(0);
   
   // RSI analysis
   analysis.RSIScore = GetRSIAtTouch(0);
   
   // Higher timeframe alignment
   analysis.HigherTFAligned = CheckHigherTFAlignment(trend);
   
   // Calculate bounce strength
   analysis.BounceStrength = CalculateBounceStrength(0, trend);
   
   // Score calculation (0-6 criteria)
   int score = 0;
   
   // Criterion 1: Reversal pattern
   if(reversalPattern) score++;
   
   // Criterion 2: Volume confirmation
   if(analysis.VolumeRatio > 1.5) score++;
   
   // Criterion 3: Next candle closes above/below EMA
   bool nextCandleConfirms = false;
   if(trend == DIRECTION_BULLISH && close[1] > targetEMA)
      nextCandleConfirms = true;
   else if(trend == DIRECTION_BEARISH && close[1] < targetEMA)
      nextCandleConfirms = true;
   if(nextCandleConfirms) score++;
   
   // Criterion 4: RSI bounce
   if(trend == DIRECTION_BULLISH && analysis.RSIScore >= 40 && analysis.RSIScore <= 50)
      score++;
   else if(trend == DIRECTION_BEARISH && analysis.RSIScore >= 50 && analysis.RSIScore <= 60)
      score++;
   
   // Criterion 5: Higher TF alignment
   if(analysis.HigherTFAligned) score++;
   
   // Criterion 6: Touch distance (not too far)
   double localATR[];
   ArraySetAsSeries(localATR, true);
   if(CopyBuffer(m_atrHandle, 0, 0, 1, localATR) > 0)
   {
      if(touchDistance < localATR[0] * 0.3) score++;
   }
   
   // Classify based on score
   if(score >= 4)
   {
      analysis.TouchType = TOUCH_HEALTHY_SUPPORT;
      analysis.IsValidBounce = true;
   }
   else if(score >= 2)
   {
      analysis.TouchType = TOUCH_WEAK_SUPPORT;
      analysis.IsValidBounce = (score >= 3);
   }
   else
   {
      // Check if it's a break through
      bool closesThrough = false;
      if(trend == DIRECTION_BULLISH && close[0] < targetEMA)
         closesThrough = true;
      else if(trend == DIRECTION_BEARISH && close[0] > targetEMA)
         closesThrough = true;
      
      if(closesThrough && analysis.VolumeRatio > 2.0)
      {
         analysis.TouchType = TOUCH_BREAK_THROUGH;
      }
      else if(analysis.TouchCount >= 3)
      {
         analysis.TouchType = TOUCH_CHOP_ZONE;
      }
      else
      {
         analysis.TouchType = TOUCH_FALSE_BREAKOUT;
      }
      analysis.IsValidBounce = false;
   }
   
   // Calculate confidence score
   analysis.ConfidenceScore = (score / 6.0) * 100.0;
   
   return analysis;
}

//+------------------------------------------------------------------+
//| Get Touch Type                                                   |
//+------------------------------------------------------------------+
ENUM_EMA_TOUCH_TYPE CEMATouchClassifier::GetTouchType(ENUM_DIRECTION trend, int emaType = 0)
{
   STouchAnalysis analysis = ClassifyEMATouch(trend, emaType);
   return analysis.TouchType;
}

//+------------------------------------------------------------------+
//| Get Touch Confidence                                             |
//+------------------------------------------------------------------+
double CEMATouchClassifier::GetTouchConfidence(ENUM_DIRECTION trend, int emaType = 0)
{
   STouchAnalysis analysis = ClassifyEMATouch(trend, emaType);
   return analysis.ConfidenceScore;
}

//+------------------------------------------------------------------+
//| Is Healthy Pullback                                              |
//+------------------------------------------------------------------+
bool CEMATouchClassifier::IsHealthyPullback(ENUM_DIRECTION trend)
{
   STouchAnalysis analysis = ClassifyEMATouch(trend, 0);
   return (analysis.TouchType == TOUCH_HEALTHY_SUPPORT && analysis.IsValidBounce);
}

//+------------------------------------------------------------------+
//| Is Failed Breakout                                               |
//+------------------------------------------------------------------+
bool CEMATouchClassifier::IsFailedBreakout(ENUM_DIRECTION trend)
{
   STouchAnalysis analysis = ClassifyEMATouch(trend, 0);
   return (analysis.TouchType == TOUCH_BREAK_THROUGH || analysis.TouchType == TOUCH_FALSE_BREAKOUT);
}

//+------------------------------------------------------------------+
//| Is Chop Zone                                                     |
//+------------------------------------------------------------------+
bool CEMATouchClassifier::IsChopZone()
{
   STouchAnalysis analysis = ClassifyEMATouch(DIRECTION_NEUTRAL, 0);
   return (analysis.TouchType == TOUCH_CHOP_ZONE || analysis.TouchCount >= 3);
}

//+------------------------------------------------------------------+
//| Analyze Candle Pattern                                           |
//+------------------------------------------------------------------+
bool CEMATouchClassifier::AnalyzeCandlePattern(int shift, ENUM_DIRECTION trend)
{
   double open[], high[], low[], close[];
   ArraySetAsSeries(open, true);
   ArraySetAsSeries(high, true);
   ArraySetAsSeries(low, true);
   ArraySetAsSeries(close, true);
   
   if(CopyOpen(m_symbol, m_timeframe, shift, 3, open) <= 0) return false;
   if(CopyHigh(m_symbol, m_timeframe, shift, 3, high) <= 0) return false;
   if(CopyLow(m_symbol, m_timeframe, shift, 3, low) <= 0) return false;
   if(CopyClose(m_symbol, m_timeframe, shift, 3, close) <= 0) return false;
   
   if(trend == DIRECTION_BULLISH)
   {
      // Hammer pattern
      double body = MathAbs(close[0] - open[0]);
      double lowerShadow = MathMin(open[0], close[0]) - low[0];
      double upperShadow = high[0] - MathMax(open[0], close[0]);
      
      bool isHammer = (lowerShadow > body * 2 && upperShadow < body * 0.5 && close[0] > open[0]);
      
      // Bullish engulfing
      bool isBullishEngulfing = (close[0] > open[1] && open[0] < close[1] && 
                                 close[0] > close[1] && open[0] < open[1] &&
                                 close[0] > open[0] && close[1] < open[1]);
      
      return (isHammer || isBullishEngulfing);
   }
   else if(trend == DIRECTION_BEARISH)
   {
      // Shooting star pattern
      double body = MathAbs(close[0] - open[0]);
      double lowerShadow = MathMin(open[0], close[0]) - low[0];
      double upperShadow = high[0] - MathMax(open[0], close[0]);
      
      bool isShootingStar = (upperShadow > body * 2 && lowerShadow < body * 0.5 && close[0] < open[0]);
      
      // Bearish engulfing
      bool isBearishEngulfing = (close[0] < open[1] && open[0] > close[1] && 
                                 close[0] < close[1] && open[0] > open[1] &&
                                 close[0] < open[0] && close[1] > open[1]);
      
      return (isShootingStar || isBearishEngulfing);
   }
   
   return false;
}

//+------------------------------------------------------------------+
//| Calculate Volume Ratio                                           |
//+------------------------------------------------------------------+
double CEMATouchClassifier::CalculateVolumeRatio(int shift)
{
   double volBuf[];
   ArraySetAsSeries(volBuf, true);
   if(CopyBuffer(m_volumeHandle, 0, shift, 20, volBuf) <= 0) return 1.0;
   
   double avgVolume = 0;
   for(int i = 1; i < 20; i++)
   {
      avgVolume += volBuf[i];
   }
   avgVolume /= 19.0;
   
   if(avgVolume <= 0) return 1.0;
   
   return volBuf[0] / avgVolume;
}

//+------------------------------------------------------------------+
//| Get RSI At Touch                                                 |
//+------------------------------------------------------------------+
double CEMATouchClassifier::GetRSIAtTouch(int shift)
{
   double localRSI[];
   ArraySetAsSeries(localRSI, true);
   if(CopyBuffer(m_rsiHandle, 0, shift, 1, localRSI) <= 0) return 50.0;
   
   return localRSI[0];
}

//+------------------------------------------------------------------+
//| Check Higher TF Alignment                                        |
//+------------------------------------------------------------------+
bool CEMATouchClassifier::CheckHigherTFAlignment(ENUM_DIRECTION trend)
{
   // This would require higher timeframe EMA handles
   // For now, return true as placeholder
   // In full implementation, check higher TF EMA alignment
   return true;
}

//+------------------------------------------------------------------+
//| Count Recent Touches                                             |
//+------------------------------------------------------------------+
int CEMATouchClassifier::CountRecentTouches(int bars, double fastEMAVal, double slowEMAVal)
{
   double high[], low[], close[];
   ArraySetAsSeries(high, true);
   ArraySetAsSeries(low, true);
   ArraySetAsSeries(close, true);
   
   if(CopyHigh(m_symbol, m_timeframe, 0, bars, high) <= 0) return 0;
   if(CopyLow(m_symbol, m_timeframe, 0, bars, low) <= 0) return 0;
   if(CopyClose(m_symbol, m_timeframe, 0, bars, close) <= 0) return 0;
   
   double localATR2[];
   ArraySetAsSeries(localATR2, true);
   if(CopyBuffer(m_atrHandle, 0, 0, 1, localATR2) <= 0) return 0;
   
   double touchThreshold = localATR2[0] * 0.1;
   int touchCount = 0;
   
   for(int i = 0; i < bars; i++)
   {
      // Check if price touched fast EMA
      if(MathAbs(low[i] - fastEMAVal) < touchThreshold || 
         MathAbs(high[i] - fastEMAVal) < touchThreshold)
      {
         touchCount++;
      }
      // Check if price touched slow EMA
      else if(MathAbs(low[i] - slowEMAVal) < touchThreshold || 
              MathAbs(high[i] - slowEMAVal) < touchThreshold)
      {
         touchCount++;
      }
   }
   
   return touchCount;
}

//+------------------------------------------------------------------+
//| Calculate Bounce Strength                                       |
//+------------------------------------------------------------------+
double CEMATouchClassifier::CalculateBounceStrength(int shift, ENUM_DIRECTION trend)
{
   double close[];
   ArraySetAsSeries(close, true);
   if(CopyClose(m_symbol, m_timeframe, shift, 3, close) <= 0) return 0;
   
   if(trend == DIRECTION_BULLISH)
   {
      // Measure how much price moved up after touch
      if(close[0] > close[1] && close[1] > close[2])
         return 100.0;
      else if(close[0] > close[1])
         return 50.0;
   }
   else if(trend == DIRECTION_BEARISH)
   {
      // Measure how much price moved down after touch
      if(close[0] < close[1] && close[1] < close[2])
         return 100.0;
      else if(close[0] < close[1])
         return 50.0;
   }
   
   return 0.0;
}
//+------------------------------------------------------------------+


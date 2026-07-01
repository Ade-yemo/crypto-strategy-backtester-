function final_form_with_gui()
    % Create UI Figure
    fig = uifigure('Name', 'Crypto Strategy Backtester', 'Position', [100 100 500 350]);

    % UI Components
%     uilabel(fig, 'Text', 'Coin ID or Name:', 'Position', [20 300 130 22]);
    coinInput = uieditfield(fig, 'text', 'Position', [150 300 150 22]);

    uilabel(fig, 'Text', 'Time Interval:', 'Position', [20 260 100 22]);
    intervalInput = uieditfield(fig, 'text', 'Position', [120 260 150 22]);

    uilabel(fig, 'Text', 'Leverage:', 'Position', [20 220 100 22]);
    leverageDropdown = uidropdown(fig, 'Items', {'5', '10', '15', '20', '25', '30', 'Manual'}, ...
        'Position', [120 220 100 22], 'ValueChangedFcn', @(src, event) onLeverageChange(src));

    uilabel(fig, 'Text', 'Manual Leverage:', 'Position', [20 180 100 22]);
    leverageManual = uieditfield(fig, 'numeric', 'Position', [120 180 100 22], 'Visible', 'off');

    uilabel(fig, 'Text', 'Capital (USD):', 'Position', [20 140 100 22]);
    capitalInput = uieditfield(fig, 'numeric', 'Position', [120 140 100 22]);

    uibutton(fig, 'Text', 'Run Backtest', 'Position', [180 80 120 30], 'ButtonPushedFcn', @(btn,event) runBacktest());

    % Callback for leverage dropdown
    function onLeverageChange(src)
        if strcmp(src.Value, 'Manual')
            leverageManual.Visible = 'on'; % Show manual leverage input
        else
            leverageManual.Visible = 'off'; % Hide manual leverage input
        end
    end

    % Backtest run function
    function runBacktest()
        persistent coinList cacheTimestamp
        % Refresh coin list every 12 hours
        if isempty(coinList) || (now - cacheTimestamp)*24 > 12
            try
                opts = weboptions('Timeout',15);
                coinList = webread('https://api.coingecko.com/api/v3/coins/list', opts);
                cacheTimestamp = now;
            catch
                uialert(fig, 'Failed to load coin list from CoinGecko. Check your internet.', 'Data Fetch Error');
                return;
            end
        end

        userInput = strtrim(coinInput.Value);
        if isempty(userInput)
            uialert(fig, 'Please enter a coin name or ID.', 'Input Error');
            return;
        end

        coinID = findCoinID(userInput, coinList);
        if isempty(coinID)
            uialert(fig, sprintf('Coin "%s" not found on CoinGecko. Try another name or symbol.', userInput), 'Coin Not Found');
            return;
        end

        timeInterval = strtrim(intervalInput.Value);
        capital = capitalInput.Value;

        if isempty(timeInterval)
            uialert(fig, 'Please enter a valid Time Interval (e.g., 1h or 1d).', 'Input Error');
            return;
        end
        if isempty(capital) || ~isnumeric(capital) || capital <= 0
            uialert(fig, 'Please enter a valid positive Capital amount.', 'Input Error');
            return;
        end

        if strcmp(leverageDropdown.Value, 'Manual')
            leverage = leverageManual.Value;
            if isempty(leverage) || ~isnumeric(leverage) || leverage <= 0
                uialert(fig, 'Please enter a valid positive Manual Leverage.', 'Input Error');
                return;
            end
        else
            leverage = str2double(leverageDropdown.Value);
        end

        % Parse time interval string
        if endsWith(timeInterval, 'h')
            hours = str2double(extractBefore(timeInterval, 'h'));
            if isnan(hours) || hours <= 0
                uialert(fig, 'Invalid hour interval. Use format like 1h.', 'Format Error');
                return;
            end
            days = hours / 24;
            interval = 'hourly';
        elseif endsWith(timeInterval, 'd')
            days = str2double(extractBefore(timeInterval, 'd'));
            if isnan(days) || days <= 0
                uialert(fig, 'Invalid day interval. Use format like 1d.', 'Format Error');
                return;
            end
            interval = 'daily';
        else
            uialert(fig, 'Invalid interval format. Use like 1h or 1d.', 'Format Error');
            return;
        end

        % Fetch CoinGecko data
        try
            data = fetchFromCoinGecko(coinID, days, interval);
        catch ME
            uialert(fig, ['Data fetch failed: ', ME.message], 'Fetch Error');
            return;
        end

        prices = data.prices;
        volumes = data.volumes;

        % Strategies list (name and function handle)
        strategies = {
            'MACD_RSI', @macdRsiSignal;
            'MACD_RSI_VMC', @macdRsiVmcSignal;
            'SMA_RSI', @smaRsiSignal;
            'SMA_RSI_VMC', @smaRsiVmcSignal;
            'Bollinger_Stochastic', @bollingerStochasticSignal;
            'Bollinger_Stochastic_VMC', @bollingerStochasticVmcSignal;
            'VMC', @vmcSignal;
        };

        feeRate = 0.001;
        stopLossPct = 0.02;
        takeProfitPct = 0.03;

        results = struct;
        for i = 1:size(strategies,1)
            name = strategies{i,1};
            func = strategies{i,2};
            winRate = backtestStrategy(prices, func);
            results.(name).winRate = winRate;
        end

        % Choose best strategy by highest win rate
        names = fieldnames(results);
        bestWinRate = -inf;
        bestStrategy = '';
        for i=1:length(names)
            if results.(names{i}).winRate > bestWinRate
                bestWinRate = results.(names{i}).winRate;
                bestStrategy = names{i};
            end
        end

        bestFunc = [];
        for i = 1:size(strategies,1)
            if strcmp(strategies{i,1}, bestStrategy)
                bestFunc = strategies{i,2};
                break;
            end
        end

        [action, suggested_entry, tp, sl, rr, final_profit, final_loss] = ...
            generateTradeSignalWithBestStrategy(prices, bestFunc, leverage, capital);

        msg = sprintf([...
            'Best Strategy: %s\n' ...
            'Win Rate: %.2f%%\n' ...
            'Latest Price: %.4f\n' ...
            'Trade Action: %s\n' ...
            'Suggested Entry: %.4f\n' ...
            'Take Profit: %.4f\n' ...
            'Stop Loss: %.4f\n' ...
            'Risk/Reward Ratio: %.2f\n' ...
            'Estimated Profit (USD): %.2f\n' ...
            'Estimated Loss (USD): %.2f\n'], ...
            bestStrategy, bestWinRate, prices(end), action, suggested_entry, tp, sl, rr, final_profit, final_loss);

        uialert(fig, msg, 'Backtest Result');
    end

    % Coin ID finder from CoinGecko coin list: exact and partial match in id, symbol, or name
    function coinID = findCoinID(inputStr, coinList)
        lowerInput = lower(inputStr);
        isExact = strcmpi(lower({coinList.id}), lowerInput) | ...
                  strcmpi(lower({coinList.symbol}), lowerInput) | ...
                  strcmpi(lower({coinList.name}), lowerInput);
        idxExact = find(isExact, 1);
        if ~isempty(idxExact)
            coinID = coinList(idxExact).id;
            return;
        end

        idxPartialName = find(contains(lower({coinList.name}), lowerInput));
        idxPartialSymbol = find(contains(lower({coinList.symbol}), lowerInput));
        candidates = unique([idxPartialName idxPartialSymbol]);
        if ~isempty(candidates)
            coinID = coinList(candidates(1)).id;
        else
            coinID = '';
        end
    end
end

% Fetch historical price and volume data from CoinGecko
function data = fetchFromCoinGecko(coinID, days, interval)
    try
        options = weboptions('Timeout', 30);
        url = sprintf('https://api.coingecko.com/api/v3/coins/%s/market_chart', coinID);
        params = {'vs_currency', 'usd', 'days', num2str(days), 'interval', interval};
        result = webread(url, params{:}, options);

        if isnumeric(result.prices)
            data.prices = result.prices(:,2);
            data.volumes = result.total_volumes(:,2);
        elseif iscell(result.prices)
            data.prices = cell2mat(result.prices(:,2));
            data.volumes = cell2mat(result.total_volumes(:,2));
        else
            error('Unexpected data format from CoinGecko');
        end
    catch ME
        error(['Failed fetching data from CoinGecko: ', ME.message]);
    end
end

% Backtest a strategy given prices and signal function, returns win rate
function winRate = backtestStrategy(prices, signalFunc)
    signals = signalFunc(prices);
    n = length(prices);
    wins = 0;
    totalTrades = 0;
    holding = false;
    entryPrice = 0;
    stopLossPct = 0.02;   % Default stop loss 2%
    takeProfitPct = 0.03; % Default take profit 3%

    for i = 2:n-1
        if ~holding && signals(i) == 1
            holding = true;
            entryPrice = prices(i);
            sl = entryPrice * (1 - stopLossPct);
            tp = entryPrice * (1 + takeProfitPct);
            totalTrades = totalTrades + 1;
        elseif holding
            if prices(i) <= sl
                holding = false;
            elseif prices(i) >= tp
                wins = wins + 1;
                holding = false;
            elseif i == n -1
                holding = false; % Close trade at last available price
            end
        end
    end

    if totalTrades == 0
        winRate = 0;
    else
        winRate = (wins / totalTrades) * 100;
    end
end

% Generate trade signal with recommended entry, tp, sl
function [action, suggested_entry, tp, sl, rr, final_profit, final_loss] = ...
    generateTradeSignalWithBestStrategy(prices, signalFunc, leverage, capital)

    latest_price = prices(end);
    [~,~,macd_line, signal_line, rsi, atr] = calculateIndicators(prices);

    latest_rsi = rsi(end);
    atr_val = atr(end);

    signals = signalFunc(prices);

    if signals(end) && latest_rsi < 70
        action = 'BUY';
        suggested_entry = latest_price - 0.5 * atr_val;
        tp = latest_price + 2 * atr_val;
        sl = latest_price - atr_val;
    elseif ~signals(end) && latest_rsi > 30
        action = 'SELL';
        suggested_entry = latest_price + 0.5 * atr_val;
        tp = latest_price - 2 * atr_val;
        sl = latest_price + atr_val;
    else
        action = 'HOLD';
        suggested_entry = NaN;
        tp = NaN;
        sl = NaN;
    end

    if strcmp(action, 'HOLD')
        rr = NaN;
        final_profit = NaN;
        final_loss = NaN;
    else
        risk = abs(latest_price - sl);
        reward = abs(tp - latest_price);
        rr = reward / max(risk, eps);
        profit = reward * leverage;
        loss = risk * leverage;
        final_profit = profit * (capital / latest_price);
        final_loss = loss * (capital / latest_price);
    end
end

% Calculate technical indicators: SMA, MACD, RSI, ATR
function [sma20, sma50, macd_line, signal_line, rsi, atr] = calculateIndicators(prices)
    N = length(prices);
    sma20 = movmean(prices, min(20,N));
    sma50 = movmean(prices, min(50,N));

    ema12 = ema(prices,12);
    ema26 = ema(prices,26);
    macd_line = ema12 - ema26;

    signal_line = ema(macd_line,9);

    rsi = computeRSI(prices,14);

    tr = [NaN; abs(diff(prices))];
    atr = movmean(tr, min(14,N));
end

% EMA Calculation
function emaValues = ema(data, period)
    alpha = 2/(period+1);
    emaValues = zeros(size(data));
    emaValues(1) = data(1);
    for i = 2:length(data)
        emaValues(i) = alpha*data(i) + (1-alpha)*emaValues(i-1);
    end
end

% Compute RSI
function rsi = computeRSI(data, period)
    delta = diff(data);
    delta = [0; delta];
    gain = max(delta,0);
    loss = max(-delta,0);
    avg_gain = movmean(gain,period);
    avg_loss = movmean(loss,period);
    rs = avg_gain ./ max(avg_loss, eps);
    rsi = 100 - 100 ./ (1 + rs);
end

% Strategy functions: emit signal 1 for buy, 0 for no buy
function s = macdRsiSignal(p)
    [~, ~, macd_line, signal_line, rsi, ~] = calculateIndicators(p);
    s = double((macd_line > signal_line) & (rsi > 50));
end

function s = macdRsiVmcSignal(p)
    [~, ~, macd_line, signal_line, rsi, ~] = calculateIndicators(p);
    s = double((macd_line > signal_line) & (rsi > 50) & (vmc(p) > 0));
end

function s = smaRsiSignal(p)
    sma50 = movmean(p, min(50,length(p)));
    [~, ~, ~, ~, rsi, ~] = calculateIndicators(p);
    s = double((p > sma50) & (rsi > 50));
end

function s = smaRsiVmcSignal(p)
    sma50 = movmean(p, min(50,length(p)));
    [~, ~, ~, ~, rsi, ~] = calculateIndicators(p);
    s = double((p > sma50) & (rsi > 50) & (vmc(p) > 0));
end

function s = bollingerStochasticSignal(p)
    [u, ~] = Bollinger(p,20);
    so = stochasticOscillator(p);
    s = double((p > u) & (so < 20));
end

function s = bollingerStochasticVmcSignal(p)
    [u, ~] = Bollinger(p,20);
    so = stochasticOscillator(p);
    s = double((p > u) & (so < 20) & (vmc(p) > 0));
end

function s = vmcSignal(p)
    s = double(vmc(p) > 0);
end

% Bollinger Bands calculation
function [u, l] = Bollinger(p, period)
    smaVal = movmean(p, min(period,length(p)));
    stdDev = movstd(p, min(period,length(p)));
    u = smaVal + 2*stdDev;
    l = smaVal - 2*stdDev;
end

% Stochastic oscillator calculation
function s = stochasticOscillator(p)
    n = length(p);
    if n < 14
        s = 50*ones(size(p));
        return;
    end
    s = zeros(size(p));
    for i = 14:n
        lowestLow = min(p(i-13:i));
        highestHigh = max(p(i-13:i));
        if highestHigh - lowestLow == 0
            s(i) = 50;
        else
            s(i) = 100*(p(i)-lowestLow) / (highestHigh - lowestLow);
        end
    end
    s(1:13) = s(14);
end

% Volatility Momentum Change calculation
function v = vmc(p)
    window = min(14, length(p));
    v_std = movstd(p, window);
    diffV = [0; diff(v_std)];
    v = double(diffV > 0);
end
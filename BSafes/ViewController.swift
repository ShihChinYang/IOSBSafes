//
//  ViewController.swift
//  BSafes
//
//  Created by MacBook Pro - SYang on 6/20/24.
//

import UIKit
import WebKit
import StoreKit

extension URL {
    var typeIdentifier: String? {
        return (try? resourceValues(forKeys: [.typeIdentifierKey]))?.typeIdentifier
    }
    var localizedName: String? {
        return (try? resourceValues(forKeys: [.localizedNameKey]))?.localizedName
    }
}

class ViewController: UIViewController, WKNavigationDelegate, WKDownloadDelegate, WKUIDelegate, WKScriptMessageHandler, UIDocumentInteractionControllerDelegate, GCDWebServerDelegate {
    
    let webServer = GCDWebServer()
    var webView: WKWebView!
    var localHost: String!
    var timer: Timer? = nil
    var appLoaded: Bool = false
    var fileDestinationURL: URL?
    var pingCount = 0
    let documentInteractionController = UIDocumentInteractionController()
    // Load the web app from a dev server on the LAN instead of the bundled GCDWebServer.
    // Never true in Release builds.

    let testWith3000 = false

    let devServerURL = "http://192.168.1.141:3000" // "http://192.168.1.141:3060 "http://localhost:3000"

    func addWebView() {
        let webViewConfiguration = WKWebViewConfiguration();
        // The dev server's LAN IP isn't an app-bound domain, so lift the restriction while testing.
        webViewConfiguration.limitsNavigationsToAppBoundDomains = !testWith3000;
        self.webView = WKWebView(frame: .zero, configuration: webViewConfiguration)
        self.webView.autoresizingMask = [.flexibleWidth, .flexibleHeight ]
        self.webView.navigationDelegate = self
        self.webView.uiDelegate = self
        webView.isInspectable = true
        let contentController = self.webView.configuration.userContentController
        contentController.add(self, name: "toggleMessageHandler")
        self.view = self.webView
    }
    
    func startServer () {
        if let webserverPort = Bundle.main.infoDictionary?["WEBSERVER_PORT"] as? String {
            print("WEBSERVER_PORT is: \(webserverPort)")
            let subdir = Bundle.main.resourceURL!.appendingPathComponent("out").path
            webServer.delegate = self
            webServer.addGETHandler(forBasePath: "/", directoryPath: subdir, indexFilename: "index.html", cacheAge: 3600, allowRangeRequests: true)
            do {
                try webServer.start(options:[
                    "Port": Int(webserverPort) ?? 8080,
                    "BindToLocalhost": true
                ])
            } catch {
                fatalError("Can't start GCD web server")
            }
        } else {
            fatalError("Missing WEBSERVER_PORT")
        }
    }
    
    func webServerDidStart(_ server: GCDWebServer) {
        print("Server did start: \(webServer.serverURL, default: "")")
        if appLoaded {
            return;
        }
        let url: URL!
        let sandboxTesting = true
        if let webserverPort = Bundle.main.infoDictionary?["WEBSERVER_PORT"] as? String {
            if !testWith3000 {
                url = URL(string: "http://localhost:\(webserverPort)")!
                self.localHost = "http://localhost:\(webserverPort)"
            } else {
                url = URL(string: devServerURL)!
                self.localHost = devServerURL
            }
            self.webView.load(URLRequest(url: url))
        } else {
            print("Missing WEBSERVER PORT")
        }
    }
    
    @objc func fireTimer() {
        print("Timer fired! appLoaded:\(appLoaded), pingCount:\(pingCount)")
        pingCount += 1
        if pingCount > 2 && appLoaded == false {
            //print("pingCount is greater than 2, reload webview")
            //webView?.reload();
        }
        DispatchQueue.main.async {
            let script = "window.bsafesNative.pingFromNative();"
            self.webView.evaluateJavaScript(script) { (result, error) in
                if let result = result {
                    print("pingFromNative result: \(result)")
                    self.appLoaded = true
                } else if let error = error {
                    print("An error occurred: \(error)")
                    //self.addWebView()
                }
            }
        }
    }
    
    override func loadView() {
        addWebView()
    }
    
    @objc func appDidBecomeActive() {
        print("App did become active (UIViewController)")
        if(appLoaded){
            let script = "window.bsafesNative.pingFromNative();"
            webView.evaluateJavaScript(script) { (result, error) in
                if let result = result {
                    print("pingFromNative result: \(result)")
                } else if let error = error {
                    print("An error occurred: \(error)")
                }
            }
        }
    }
    
    override func viewDidLoad() {
        super.viewDidLoad()
        startServer()
        NotificationCenter.default.addObserver(self, selector: #selector(appDidBecomeActive), name: UIApplication.didBecomeActiveNotification, object: nil)
    }
    
    func webView(_ webView:WKWebView, didStartProvisionalNavigation navigation:WKNavigation) {
        print("webView didStartProvisionalNavigation")
        if let urlString = webView.url?.absoluteString {
            print("URL: \(urlString)")
            // Update UI, save the URL, etc.
        }
        if(timer != nil){
            timer?.invalidate()
            timer = nil
        }
    }
    
    func webView(_ webView:WKWebView, didFinish navigation:WKNavigation) {
        print("webView didFinish")
        if let urlString = webView.url?.absoluteString {
            print("URL: \(urlString)")
            // Update UI, save the URL, etc.
        }
        if(timer==nil){
            timer = Timer.scheduledTimer(timeInterval: 1.0, target: self, selector: #selector(fireTimer), userInfo: nil, repeats: true)
        }
    }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        let ac = UIAlertController(title: nil,
                                   message: message,
                                   preferredStyle: .alert)
        ac.addAction(UIAlertAction(title: "Ok",
                                   style: .default) { _ in
            completionHandler()
        })
        present(ac, animated: true)
    }
    
    func webView(_ webView: WKWebView,
                 runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo,
                 completionHandler: @escaping (Bool) -> Void) {
        let alertController = UIAlertController(title: nil, message: message, preferredStyle: .actionSheet)
        alertController.addAction(UIAlertAction(title: "Ok", style: .default, handler: { (action) in
            completionHandler(true)
        }))
        alertController.addAction(UIAlertAction(title: "Cancel", style: .default, handler: { (action) in
            completionHandler(false)
        }))
        self.present(alertController, animated: true, completion: nil)
    }
    
    
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let dict = message.body as? [String : String] else {
            return
        }
        
        appLoaded = true
        
        if let action = dict["action"] {
            print("Action request from webview: \(action)")
            switch action {
            case "getAccessKey":
                let localhostAccessKeyId = AccessKeyInfo.localhostAccessKeyId
                let localhostAccessKey = AccessKeyInfo.localhostAccessKey
                
                let script = "window.bsafesNative.accessKeyWebCall({localhostAccessKeyId:\"\(localhostAccessKeyId)\", localhostAccessKey:\"\(localhostAccessKey)\"});"
                
                webView.evaluateJavaScript(script) { (result, error) in
                    if let result = result {
                        print("Label is updated with message: \(result)")
                    } else if let error = error {
                        print("An error occurred: \(error)")
                    }
                }
            case "checkout":
                 guard let planId = dict["planId"] else {
                       return
                 }
                 print(planId)
                 guard let appleClientSecret = dict["appleClientSecret"] else {
                       return
                 }
                 print(appleClientSecret)
                 guard let paymentUUIDString = dict["paymentUUID"], let paymentUUID = UUID(uuidString: paymentUUIDString) else {
                       handleCheckoutError("Invalid transaction")
                       return
                 }
                 checkout(planId, withSecret: appleClientSecret, withPaymentUUID: paymentUUID)
            case "finishTransaction":
                 print("finishTransaction")
                 guard let transactionIdString = dict["transactionId"], let transactionId = UInt64(transactionIdString) else {
                       return
                 }
                 Task {
                       let finished = await Checkout.finishTransaction(withId: transactionId)
                       print("Transaction \(transactionId) finished: \(finished)")
                 }
            case "checkUnfinishedTransaction":
                 guard let paymentUUIDString = dict["paymentUUID"], let paymentUUID = UUID(uuidString: paymentUUIDString) else {
                       callWeb("window.bsafesNative.unfinishedTransactionWebCall({status: \"none\"})")
                       return
                 }
                 Task { @MainActor in
                       if let transaction = await Checkout.findUnfinishedTransaction(forPaymentUUID: paymentUUID) {
                           callWeb("window.bsafesNative.unfinishedTransactionWebCall({status: \"ok\", transaction: \(transactionJSON(transaction))});")
                       } else {
                           callWeb("window.bsafesNative.unfinishedTransactionWebCall({status: \"none\"})")
                       }
                 }
            case "requestReview":
                StoreKitHelper.displayStoreKit()
            default:
                print(action)
            }
        }
    }
    
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, preferences: WKWebpagePreferences, decisionHandler: @escaping (WKNavigationActionPolicy, WKWebpagePreferences) -> Void) {
        //print(navigationAction)
        if navigationAction.shouldPerformDownload {
            decisionHandler(.download, preferences)
            return
        }
        if navigationAction.navigationType == .linkActivated  {
            if let url = navigationAction.request.url {
                if let host = url.host, !host.hasPrefix("v2.bsafes.com"), !host.hasPrefix("www.bsafes.com"), !host.hasPrefix("bsafes.com") {
                    UIApplication.shared.open(url)
                    decisionHandler(.cancel, preferences)
                    return
                } else {
                    let path = url.path
                    if path == "/external/payment" {
                        let bsafesHost = "https://v2.bsafes.com"
                        let externalURL = URL(string: "\(bsafesHost)/logIn?toPath=/services/payment")
                        guard (externalURL != nil) else {
                            return
                        }
                        UIApplication.shared.open(externalURL!)
                        decisionHandler(.cancel, preferences)
                        return
                    } else {
                        if let host = url.host, !host.hasPrefix("localhost") {
                            let path = url.path
                            let internalURL = URL(string: "\(localHost!)\(path)")
                            guard (internalURL != nil) else {
                                return
                            }
                            webView.load(URLRequest(url: internalURL!))
                            decisionHandler(.cancel, preferences)
                        } else {
                            decisionHandler(.allow, preferences)
                        }
                        return
                    }
                }
            }
        } else {
            //print("not a user link")
            decisionHandler(.allow, preferences)
            return
        }
    }
    
    func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse, decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        if navigationResponse.canShowMIMEType {
            decisionHandler(.allow)
        } else {
            decisionHandler(.download)
        }
    }
    
    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        download.delegate = self
    }
    
    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename: String, completionHandler: @escaping (URL?) -> Void) {
        let script = "window.bsafesNative.iOSActivityWebCall({activity:1})"
        
        webView.evaluateJavaScript(script) { (result, error) in
            if let result = result {
                print("Javascript retures: \(result)")
            } else if let error = error {
                print("A javascript error occurred: \(error)")
            }
        }
        let tempDirectory = FileManager.default.temporaryDirectory
        let tempFolderName = UUID().uuidString
        let tempDirectoryPath = tempDirectory.appendingPathComponent(tempFolderName, isDirectory:true)
        do {
            try FileManager.default.createDirectory(at: tempDirectoryPath, withIntermediateDirectories: false)
        } catch {
            debugPrint(error)
            return
        }
        let url = tempDirectoryPath.appendingPathComponent(suggestedFilename, isDirectory: false)
        fileDestinationURL = url
        completionHandler(url)
    }
    
    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        print(error)
    }
    
    func share(_ url: URL) {
        documentInteractionController.url = url
        documentInteractionController.uti = url.typeIdentifier ?? "public.data, public.content"
        documentInteractionController.name = url.localizedName ?? url.lastPathComponent
        documentInteractionController.presentOptionsMenu(from: view.frame, in: view, animated: true)
        documentInteractionController.delegate = self
    }
    
    func documentInteractionControllerDidDismissOptionsMenu(_ controller: UIDocumentInteractionController) {
        print("documentInteractionController dismisssed")
        if let url = fileDestinationURL {
            do {
                try FileManager.default.removeItem(at: url)
                let script = "window.bsafesNative.iOSActivityWebCall({activity:0})"
                
                webView.evaluateJavaScript(script) { (result, error) in
                    if let result = result {
                        print("Javascript retures: \(result)")
                    } else if let error = error {
                        print("A javascript error occurred: \(error)")
                    }
                }
            } catch {
                debugPrint(error)
                return
            }
        }
    }
    
    func downloadDidFinish(_ download: WKDownload) {
        if let url = fileDestinationURL {
            share(url)
        }
    }
    
    private func checkout(_ productId: String, withSecret secret: String, withPaymentUUID paymentUUID: UUID) {
        let checkout = Checkout(forDelegate: self, forProduct: productId, withSecret: secret, withPaymentUUID: paymentUUID)
        checkout.purchase()
    }
    
    private func transactionJSON(_ transaction: Transaction) -> String {
        let purchaseTime = Int(transaction.purchaseDate.timeIntervalSince1970 * 1000);
        let sandboxTesting = true
        let appId = Bundle.main.infoDictionary?["APP_ID"] as? String
        let bundleId = Bundle.main.infoDictionary?["BUNDLE_ID"] as? String
        return "{ isSandboxTesting: \(sandboxTesting), time: \(purchaseTime), appId:\"\(appId ?? "")\", bundleId:\"\(bundleId ?? "")\",  id:\"\(transaction.id)\", originalId:\"\(transaction.originalID)\", productId:\"\(transaction.productID)\"}"
    }
    
    private func callWeb(_ script: String) {
        webView.evaluateJavaScript(script) { (result, error) in
           if let result = result {
                print("Javascript returns: \(result)")
           } else if let error = error {
                print("A javascript error occurred: \(error)")
           }
        }
    }
    
    func handleCheckoutResult(_ transaction: Transaction?) {
        if let transaction {
            print(transaction)
            callWeb("window.bsafesNative.transactionWebCall({status: \"ok\", transaction: \(transactionJSON(transaction))});")
        } else {
            callWeb("window.bsafesNative.transactionWebCall({status: \"error\"})")
        }
    }
    
    func handleCheckoutError(_ result: String) {
         let script = "window.bsafesNative.transactionWebCall({status: \"error\", error: \"\(result)\"})"
         webView.evaluateJavaScript(script) { (result, error) in
             if let result = result {
                 print("Javascript returns: \(result)")
              } else if let error = error {
                 print("An javascript error occurred: \(error)")
              }
         }
    }
    
}


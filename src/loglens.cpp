#include <fstream>
#include <iostream>
#include <string>

struct Counts {
    long long total = 0;
    long long info = 0;
    long long warning = 0;
    long long error = 0;
    long long other = 0;
};

int main(int argc, char* argv[]) {
    if (argc == 2 && std::string(argv[1]) == "--version") {
        std::cout << "loglens 1.0\n";
        return 0;
    }

    if (argc != 3) {
        std::cerr << "Usage: " << argv[0] << " <input.log> <report.txt>\n";
        return 2;
    }

    std::ifstream input(argv[1]);
    if (!input) {
        std::cerr << "Cannot open input: " << argv[1] << '\n';
        return 3;
    }

    Counts counts;
    std::string line;
    while (std::getline(input, line)) {
        ++counts.total;
        if (line.rfind("INFO ", 0) == 0) {
            ++counts.info;
        } else if (line.rfind("WARN ", 0) == 0) {
            ++counts.warning;
        } else if (line.rfind("ERROR ", 0) == 0) {
            ++counts.error;
        } else {
            ++counts.other;
        }
    }

    std::ofstream output(argv[2]);
    if (!output) {
        std::cerr << "Cannot open output: " << argv[2] << '\n';
        return 4;
    }

    output << "total=" << counts.total << '\n'
           << "info=" << counts.info << '\n'
           << "warning=" << counts.warning << '\n'
           << "error=" << counts.error << '\n'
           << "other=" << counts.other << '\n';

    if (!output) {
        std::cerr << "Cannot write report: " << argv[2] << '\n';
        return 4;
    }

    return 0;
}
